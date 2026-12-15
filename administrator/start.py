"""Start the administrator panel and register active rootless Podman sockets."""
import argparse
import fcntl
import getpass
import os
from pathlib import Path
import pwd
import secrets
import subprocess
import sys
import time

import requests


BASE = Path("/var/lib/ccnt-portainer")
BOOT = BASE / "bootstrap"
TOKEN = BASE / "api-key"
API = "https://127.0.0.1:9443/api"


def run(*args):
    subprocess.run(args, check=True)


def users():
    for runtime in sorted(Path("/run/user").glob("[0-9]*")):
        if not runtime.name.isdecimal() or int(runtime.name) == 0:
            continue
        uid = int(runtime.name)
        try:
            name = pwd.getpwuid(uid).pw_name
            sock = runtime / "podman/podman.sock"
            if (not runtime.is_symlink() and runtime.stat().st_uid == uid
                    and not sock.parent.is_symlink() and not sock.is_symlink()
                    and sock.is_socket() and sock.stat().st_uid == uid):
                yield uid, name
        except (KeyError, FileNotFoundError, PermissionError):
            continue


def prepare():
    for path in (BASE, BOOT, BASE / "data", BASE / "sockets"):
        path.mkdir(mode=0o700, exist_ok=True)
        if path.is_symlink() or path.stat().st_uid != 0:
            sys.exit(f"需要 root 所有的目录 {path}")
        path.chmod(0o700)
    password = BOOT / "password"
    if not password.exists():
        password.write_text(secrets.token_urlsafe(24))
    if not (BOOT / "server.crt").exists():
        run("openssl", "req", "-x509", "-newkey", "rsa:3072", "-nodes",
            "-days", "365", "-subj", "/CN=localhost",
            "-addext", "subjectAltName=IP:127.0.0.1,DNS:localhost",
            "-keyout", BOOT / "server.key", "-out", BOOT / "server.crt")
    for unit in ("ccnt-podman@.socket", "ccnt-podman@.service"):
        run("install", "-m", "0644", unit, "/etc/systemd/system/")
    run("systemctl", "daemon-reload")


def login(session, *, interactive=True):
    session.trust_env = False
    session.verify = str(BOOT / "server.crt")
    for attempt in range(60):
        try:
            response = session.get(API + "/status", timeout=3)
            if response.ok:
                break
        except requests.exceptions.SSLError:
            raise
        except requests.ConnectionError:
            pass
        time.sleep(1)
    else:
        sys.exit("Portainer 未就绪，请检查 sudo podman logs ccnt-portainer")
    if TOKEN.exists():
        session.headers["X-API-Key"] = TOKEN.read_text().strip()
        return
    password = (BOOT / "password").read_text().strip()
    for attempt in range(2):
        response = session.post(API + "/auth", timeout=10,
                                json={"Username": "admin", "Password": password})
        if response.ok:
            session.headers["Authorization"] = "Bearer " + response.json()["jwt"]
            if attempt:
                print("交互输入的密码仅本次有效。请用 --set-api-key 配置定时扫描凭据。", file=sys.stderr)
            return
        if attempt == 0 and interactive and sys.stdin.isatty():
            password = getpass.getpass("请输入 Portainer admin 当前密码：")
        else:
            sys.exit("Portainer 登录失败，请用 --set-api-key 配置管理员 API 令牌。")


def register(session, accounts, *, only_new=False):
    response = session.get(API + "/endpoints", timeout=30)
    response.raise_for_status()
    existing = {item["URL"]: item["Id"] for item in response.json()}
    failed = []
    added = 0
    for uid, name in accounts:
        url = f"unix:///podman/{uid}.sock"
        label = f"podman-{name}-{uid}"
        try:
            endpoint = existing.get(url)
            if only_new and endpoint is not None:
                continue
            run("systemctl", "enable", "--now", f"ccnt-podman@{uid}.socket")
            if endpoint is None:
                fields = {"Name": label, "URL": url, "EndpointCreationType": "1",
                          "ContainerEngine": "podman"}
                result = session.post(API + "/endpoints", timeout=60,
                                      files={k: (None, v) for k, v in fields.items()})
                result.raise_for_status()
                endpoint = result.json()["Id"]
                existing[url] = endpoint
                added += 1
            containers = session.get(f"{API}/endpoints/{endpoint}/docker/containers/json",
                                     params={"all": 1}, timeout=30)
            containers.raise_for_status()
            print(f"{label} 可访问，容器数 {len(containers.json())}，路径为 {url}")
        except (requests.RequestException, subprocess.CalledProcessError) as exc:
            print(f"{label} 注册或读取容器失败，{exc}", file=sys.stderr)
            failed.append(name)
    print(f"发现 {len(accounts)} 个用户套接字，新增 {added} 个环境，失败 {len(failed)} 个。")
    if failed:
        sys.exit("请检查这些账号的 Podman 服务和版本兼容性：" + ", ".join(failed))


def sync(only_new):
    accounts = list(users())
    if not accounts:
        print("未发现已启用的普通用户 Podman 套接字。")
        return
    with requests.Session() as session:
        login(session, interactive=not only_new)
        register(session, accounts, only_new=only_new)


def set_api_key():
    token = getpass.getpass("Portainer 管理员 API 令牌：").strip()
    if not token:
        sys.exit("令牌不能为空")
    with requests.Session() as session:
        session.trust_env = False
        session.verify = str(BOOT / "server.crt")
        response = session.get(API + "/endpoints", headers={"X-API-Key": token},
                               timeout=15, allow_redirects=False)
        if response.status_code != 200 or not isinstance(response.json(), list):
            sys.exit("令牌验证失败，未修改配置")
    TOKEN.write_text(token)
    TOKEN.chmod(0o600)
    print("已保存令牌。")


def main():
    parser = argparse.ArgumentParser()
    modes = parser.add_mutually_exclusive_group()
    modes.add_argument("--scan", action="store_true", help="只注册新增用户，不启动或重启面板")
    modes.add_argument("--set-api-key", action="store_true", help="设置无人值守扫描使用的 API 令牌")
    args = parser.parse_args()
    if os.geteuid() != 0:
        sys.exit("仅限宿主机管理员运行，请使用 sudo /usr/bin/python3 -I start.py")
    os.chdir(Path(__file__).resolve().parent)
    os.umask(0o077)
    os.environ["PATH"] = "/usr/sbin:/usr/bin:/sbin:/bin"
    # 启动、定时扫描和手动扫描共用锁，避免同时查询后重复注册。
    with open("/run/ccnt-portainer-scan.lock", "a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        if args.set_api_key:
            set_api_key()
            return
        if not args.scan:
            prepare()
            run("podman-compose", "-f", "docker-compose.yml", "-p", "ccnt-admin", "up", "-d")
            run("bash", "install-timer.sh")
            print("访问 https://127.0.0.1:9443，admin 初始密码位于", BOOT / "password")
        sync(args.scan)


if __name__ == "__main__":
    main()

"""Allocate host TCP ports and atomically update only their .env entries."""
import json
import os
from pathlib import Path
import re
import socket
import subprocess
import tempfile

from dotenv import dotenv_values

path = Path(".env")
config = dotenv_values(path)
keys = {"SSH_PORT": "22/tcp", "V2RAYA_PANEL_PORT": "2017/tcp"}
owned = {}
if subprocess.run(["podman", "container", "exists", "v2raya-ccnt"]).returncode == 0:
    info = json.loads(subprocess.check_output(["podman", "inspect", "v2raya-ccnt"]))[0]
    if info["State"]["Running"] and info["Config"]["Labels"].get("com.docker.compose.project.working_dir") == os.getcwd():
        for key, target in keys.items():
            for mapping in info["NetworkSettings"]["Ports"].get(target) or []:
                owned[key] = int(mapping["HostPort"])

def available(port):
    with socket.socket() as probe:
        try:
            probe.bind(("0.0.0.0", port))
        except OSError:
            return False
    return True

ports = {}
for key in keys:
    manual = os.environ.get(key, config.get(key))
    value = str(manual or owned.get(key, ""))
    if value.isascii() and value.isdigit() and (1024 if manual else 22001) <= int(value) <= (65535 if manual else 22999):
        port = int(value)
        if port not in ports.values() and (port == owned.get(key) or available(port)):
            ports[key] = port

for key in keys:
    if key not in ports:
        for port in range(22001, 23000):
            if port not in ports.values() and available(port):
                ports[key] = port
                break
        else:
            raise SystemExit("22001–22999 内没有足够的空闲端口。请在 .env 中手动设置 SSH_PORT 和 V2RAYA_PANEL_PORT，选择两个不同且空闲的端口（1024–65535），然后重新运行。")

original = path.read_text() if path.exists() else ""
lines = [line for line in original.splitlines()
         if not re.match(r"^\s*(?:export\s+)?(?:SSH_PORT|V2RAYA_PANEL_PORT)\s*=", line)]
lines.extend(f"{key}={ports[key]}" for key in keys)
updated = "\n".join(lines) + "\n"
if original != updated:
    with tempfile.NamedTemporaryFile(mode="w", dir=path.parent, delete=False) as tmp:
        tmp.write(updated)
    os.replace(tmp.name, path)
print(ports["SSH_PORT"], ports["V2RAYA_PANEL_PORT"])

# 管理员 Portainer

这是实验性配置。Portainer 官方支持范围见 [Podman FAQ](https://docs.portainer.io/faqs/installing/does-portainer-support-podman)。Ubuntu 24.04 上的 Podman 4.9 和普通账号的 rootless 环境超出该范围。请先在测试机验证容器列表、日志和测试容器的启停。

## 部署

宿主机需要 systemd、Podman、podman-compose、openssl、python3-requests 和 systemd-socket-proxyd。管理员应审核文件，从可信副本安装到仅 root 可写的目录。在本目录执行以下命令。

```bash
sudo install -d -m 0700 /opt/ccnt-portainer
sudo install -m 0600 docker-compose.yml start.py install-timer.sh ccnt-podman@.socket ccnt-podman@.service ccnt-portainer-scan.service ccnt-portainer-scan.timer /opt/ccnt-portainer/
sudo /usr/bin/python3 -I /opt/ccnt-portainer/start.py
sudo cat /var/lib/ccnt-portainer/bootstrap/password
```

用 admin 和上述初始密码登录，首次登录后修改密码。脚本重跑时若初始密码已失效，会在终端询问当前密码。不要直接运行 Compose，脚本负责初始化密码、证书、代理和环境。证书有效期为一年，到期前需更新证书和私钥并重启面板。

远程访问时，在管理员电脑运行 `ssh -N -L 19443:127.0.0.1:9443 管理员账号@宿主机`，打开 `https://127.0.0.1:19443`。首次访问请核对自签名证书指纹，可在宿主机运行 `sudo openssl x509 -in /var/lib/ccnt-portainer/bootstrap/server.crt -noout -fingerprint -sha256`。回环地址也允许宿主机其他账号访问登录页。

## 每 12 小时同步新增用户

默认启动 `start.py` 会自动安装并启用 `ccnt-portainer-scan.timer`，并立即同步一次。重复启动会更新同名系统单元，手动停用的定时器也会重新启用。已部署的面板如只需添加定时器，可在本目录单独运行 `sudo bash install-timer.sh`，不调用 Compose。

首次部署时，脚本自动生成随机密码，保存到 `/var/lib/ccnt-portainer/bootstrap/password`，并通过 `--admin-password-file` 初始化 Portainer 的 admin 账号。未设置 API 令牌时，扫描程序用该密码请求 `/api/auth`，获得临时 JWT 后访问管理接口。修改面板密码不会同步更新该文件。终端手动输入的新密码仅本次有效。

修改密码后，请用 Portainer 管理员账号创建 [API 令牌](https://docs.portainer.io/api/access)，执行下列命令并按提示输入令牌，再手动扫描一次验证。

```bash
sudo /usr/bin/python3 -I /opt/ccnt-portainer/start.py --set-api-key
sudo systemctl start ccnt-portainer-scan.service
```

验证通过后，令牌保存在宿主机 `/var/lib/ccnt-portainer/api-key`，权限为 0600。扫描时优先使用该令牌。轮换令牌时重新运行上述命令即可。

定时器按宿主机当地时间每天 00:00 和 12:00 触发，停机错过后会补跑一次。扫描只连接已运行的面板，不调用 Compose。已注册的套接字按环境 URL 跳过。定时和手动扫描共用同一个服务，手动执行不会改变下一次计划时间。

```bash
# 立即扫描
sudo systemctl start ccnt-portainer-scan.service
# 查看下次触发时间和最近的扫描结果
systemctl list-timers ccnt-portainer-scan.timer
sudo journalctl -u ccnt-portainer-scan.service -n 50 --no-pager
# 停止定时扫描，仍可手动运行
sudo systemctl disable --now ccnt-portainer-scan.timer
```

## 用户接入和移除

脚本扫描已有的 `/run/user/<UID>/podman/podman.sock`，跳过 UID 0。每个账号对应一个 systemd 代理和一个 Portainer 环境。代理以目标 UID 连接该账号的服务。面板只挂载代理目录，未挂载用户运行目录和宿主机 root 的 Podman 套接字。新增环境注册后会读取容器列表检查连接。

未启用套接字的用户在自己的宿主机登录会话中执行 `systemctl --user enable --now podman.socket`。需要退出登录后仍可用时，管理员执行 `sudo loginctl enable-linger 用户名`。启用套接字后等待定时扫描或手动触发一次。脚本不会自动删除离线环境。

注销账号或复用 UID 前，先从 Portainer 移除对应环境，再停用代理。以下以 UID 1009 为例。

```bash
sudo systemctl disable --now ccnt-podman@1009.socket
sudo systemctl stop ccnt-podman@1009.service
```

如该用户的套接字仍然存在，下次同步将重新加入。停止面板可执行 `sudo podman stop ccnt-portainer`，数据保存在 `/var/lib/ccnt-portainer/data`。

## 权限

管理面板账号仅分配给可信管理员。能使用某个 [Podman API](https://docs.podman.io/en/latest/markdown/podman-system-service.1.html) 的人可以该用户身份执行代码，访问该用户有权访问的数据。挂载目录的 `:ro` 不能限制 API 写操作。不要开放套接字权限或将管理密码交给普通用户。普通用户自建的 rootless Portainer 默认只能访问自己有权连接的套接字。

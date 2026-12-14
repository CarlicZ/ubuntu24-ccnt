# ubuntu24-ccnt

在实验室服务器上，用自己的普通账号启动一套 Ubuntu 24.04 实验环境。你可以 SSH 登录、使用 GPU，也可以在容器里以 root 安装系统软件，无需宿主机 sudo 权限。

- **自己的 Ubuntu**：每个人独立管理系统软件。容器共享宿主机内核，真实 home 挂载到原路径，代码和数据在重建后仍可使用。
- **自己的网络代理**：配套的 v2rayA 和 Ubuntu 共享容器网络，可通过个人面板配置透明代理。默认只在宿主机回环地址开放 SSH 和面板。
- **方便迁移**：系统环境可备份为镜像，个人文件、SSH 主机密钥和代理配置单独保存。

## 第一次部署：下载镜像并运行

**1. 在实验室服务器上检查环境。** 用自己的普通账号执行：

```bash
podman info --format 'rootless={{.Host.Security.Rootless}}'
podman-compose version
nvidia-ctk cdi list
test -c /dev/net/tun && echo 'TUN 设备可用'
loginctl show-user "$(id -un)" -p Linger
```

预期看到 `rootless=true`、`nvidia.com/gpu=all` 和 `Linger=yes`。linger 让用户的 systemd 管理器在退出 SSH 后继续运行。若显示 `Linger=no`，请**联系管理员**在宿主机执行以下命令，将 `alice` 换成需要部署的账号，然后重新检查：

```bash
sudo loginctl enable-linger alice
loginctl show-user alice -p Linger
```

**按需启用 Podman API socket。** 本项目使用的 `podman-compose` 直接调用 Podman CLI。若使用需要 API 的客户端，在宿主机以部署容器的普通用户执行：

```bash
systemctl --user enable --now podman.socket
systemctl --user is-active podman.socket
```

输出 `active` 表示 socket 已监听，默认路径为 `$XDG_RUNTIME_DIR/podman/podman.sock`。若只需在本次会话启动，可执行 `systemctl --user start podman.socket`。

**2. 下载项目并准备共享目录。** 在宿主机执行。已有项目副本时直接进入该目录。

```bash
git clone https://github.com/CarlicZ/ubuntu24-ccnt.git
cd ubuntu24-ccnt
```

启动脚本会检查 `share` 和 `podman-image` 两级目录的权限。若目录缺失或权限不是 `1777`，请管理员执行以下命令。所有账号都能读写这两个目录，普通用户不能删除他人的文件。

```bash
sudo mkdir -p /data/share/podman-image && sudo chmod 1777 /data/share /data/share/podman-image
```

启动脚本使用 `/data/share/podman-image/ubuntu24-ccnt-1.1.tar` 共享 Ubuntu 镜像。当前账号已有 `docker.io/smcbaq/ubuntu24-ccnt:1.1` 时直接复用，归档缺失时自动导出。当前账号没有该标签时，先从共享归档导入，只有两处都没有才从 Docker Hub 拉取并保存。v2rayA 仍按账号单独检查和拉取。

默认版本仍为 `1.1`。同一仓库的版本标签（如 `1.2`、`2.0.1`、`v2.0-rc1`）分别保存为 `ubuntu24-ccnt-<标签>.tar`，不会覆盖旧版。要切换版本，请在 `UBUNTU_IMAGE` 中指定完整镜像名和已发布的标签。

宿主机安装 `pv` 后，交互式终端会显示共享镜像导入和导出的进度。导出按镜像大小估算，导入显示归档读取进度，读完后仍需等待 Podman 处理完成。未安装 `pv` 时可正常启动。

请由可信账号首次生成归档。共享目录允许所有人创建文件，镜像标签本身不能证明来源。归档损坏或缺少完整标签时，脚本会停止并提示检查。

**3. 准备登录并启动。** 将笔记本公钥追加到宿主机账号的 `~/.ssh/authorized_keys`。已经通过该文件授权的公钥可直接复用。首次部署可使用默认镜像；已有 `.env` 的用户应核对其中的镜像选择。脚本为 SSH 和面板自动分配端口，并写入 `SSH_PORT` 和 `V2RAYA_PANEL_PORT`。

```bash
./scripts/start.sh
podman port v2raya-ccnt
podman inspect ubuntu24-ccnt --format '{{.ImageName}}'
podman exec --user "$(id -un)" ubuntu24-ccnt nvcc --version
podman exec --user "$(id -un)" ubuntu24-ccnt nvidia-smi -L
```

**4. 登录并配置代理。** 以下假设宿主机账号为 `alice@node148`，实际分配的 SSH 和面板端口为 22001、22002。请替换为自己的账号和脚本输出的端口。在笔记本执行：

```bash
ssh -J alice@node148 -p 22001 alice@127.0.0.1
# 另开笔记本终端，为面板建立隧道
ssh -N -L 127.0.0.1:12017:127.0.0.1:22002 alice@node148
```

打开 `http://127.0.0.1:12017`，设置个人面板账号，导入节点并启用透明代理。在容器内执行 `curl --noproxy '*' https://api.ipify.org` 核对节点出口。在宿主机本地也可以直接运行 `ssh -p 22001 "$(id -un)"@127.0.0.1` 登录。

**5. 管理和备份。** 默认的 1.1 镜像内置 sudo。SSH 登录后运行 `sudo -n id -u`，输出 `0` 表示当前用户可以免密管理容器。使用原版 1.0 时，可在宿主机运行 `podman exec -it --user 0 ubuntu24-ccnt bash` 进入容器 root shell。运行 `./scripts/backup-images.sh` 备份 Ubuntu 系统。真实 home、`ubuntu24-ccnt-config/ssh/`、`v2raya-config/` 和其他挂载目录需要单独备份。

AI 部署指引见 [AGENTS.md](AGENTS.md)，故障排查见[构建注意事项](docs/构建注意事项.md)。

## 进阶使用

### 环境变量

镜像和端口可在项目根目录的 `.env` 中设置，每行写一个 `变量名=值`。自定义主机名和备份数量时，在运行对应脚本的 shell 中传入。

| 变量 | 默认值 | 用途 |
|---|---|---|
| `UBUNTU_IMAGE` | `docker.io/smcbaq/ubuntu24-ccnt:1.1` | 显式设为空时按 Containerfile 构建 `localhost/ubuntu24-ccnt:base`。填写本地已有的完整镜像标签可跳过构建。已导出的同名 shell 变量优先于 `.env`。 |
| `V2RAYA_IMAGE` | `docker.io/mzz2017/v2raya:latest` | 可指定本地或 Docker Hub 镜像。显式留空时使用 Containerfile.v2raya 从上游镜像构建本地版本。 |
| `SSH_BIND_IP` | `127.0.0.1` | SSH 在宿主机上监听的地址。需要内网直连时，填宿主机实际的内网 IP。 |
| `SSH_PORT` | 自动分配 | 宿主机的 SSH 入口端口，转发到容器的 22 端口。 |
| `V2RAYA_PANEL_PORT` | 自动分配 | 宿主机的 v2rayA 面板端口，固定监听在回环地址。 |
| `CONTAINER_HOSTNAME` | 宿主机名后接 `container` | 传给启动脚本，设置 SSH 登录后看到的 Ubuntu 主机名。 |
| `KEEP_BACKUPS` | `3` | 传给备份脚本，设置保留的每日 Ubuntu 归档数；同日再次备份会覆盖当天归档。 |

例如，自定义主机名启动，或在备份时保留最近 7 个备份日：

```bash
CONTAINER_HOSTNAME=lab-gpu-01 ./scripts/start.sh
KEEP_BACKUPS=7 ./scripts/backup-images.sh
```

启动脚本会从当前宿主机账号读取 `LAB_USER`、`LAB_UID`、`LAB_GID` 和 `LAB_HOME`，用于初始化容器用户和挂载 home，无需手动填写。

已有 `.env` 指定其他镜像时，可运行 `UBUNTU_IMAGE=docker.io/smcbaq/ubuntu24-ccnt:1.1 ./scripts/start.sh` 单次使用共享镜像。`latest`、其他仓库、本地快照和源码构建均不依赖共享目录。

启动时从 22001–22999 为 SSH 和面板分别选择空闲 TCP 端口，写入项目 .env。再次启动优先沿用有效配置；SSH 默认从 22001 开始，面板取另一个空闲端口。自动范围耗尽时，按提示在 .env 手动指定两个不同的空闲端口（1024–65535）。

### CUDA 安装包

仅在 `UBUNTU_IMAGE=` 触发 Ubuntu 本地构建时，启动脚本查询 NVIDIA 最新 CUDA 13.x，为 Ubuntu 24.04 amd64 下载本地仓库包到项目的 `downloads/`。同版本复用缓存；新版本在下一次构建时下载。使用已有 Ubuntu 镜像或只构建 v2rayA 时不会下载 CUDA。

需要固定版本或离线使用现有安装包时，在项目 `.env` 设置 `CUDA_INSTALLER=/绝对路径/cuda-repo-ubuntu2404-…_amd64.deb`，也支持相对项目根目录的路径。安装包只读挂载，缓存排除在 Git 和构建上下文之外。直接执行 podman build 且未挂载安装包时，由构建容器通过官方 APT 源选择最新 CUDA 13.x。

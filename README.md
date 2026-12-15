# ubuntu24-ccnt

这是**浙江大学 CCNT 实验室的实验容器样例**。在多人共用的 GPU 服务器上，每位用户都能用普通账号通过 rootless Podman 启动自己的 Ubuntu 24.04 环境，像登录一台独立服务器一样通过 SSH 使用它。

- 🐧 **个人系统与免密 sudo**　你在容器内拥有等效 root 权限，可以自己安装软件、配置 CUDA 开发环境。容器按原路径挂载宿主机的 home 和 `/data`。
- 🌐 **网络代理隔离**　每人的 Ubuntu 和 v2rayA 共用一套独立的容器网络。你可以自行设置透明代理和校内网直连规则，其他用户各自管理自己的代理。
- 💾 **系统备份**　用 [备份脚本](scripts/backup-images.sh) 将系统和已安装的软件导出为镜像。home、实验数据和代理配置需单独备份。
- 🤖 **AI 部署与管理**　Agent 可以检查环境、部署容器、排查故障，并记录配置变更，供后续对话接着使用。

建议根据[推荐实践](docs/推荐实践.md)解决用户态网络和 Agent 使用需求，通过 [Agent 直接辅助部署](#ai-快速部署与管理)。

## 🔎 快速检查部署条件

在**服务器上用自己的普通账号**执行。以下检查适用于项目默认的 NVIDIA GPU 配置。

```bash
podman info --format 'rootless={{.Host.Security.Rootless}}'
podman-compose version
/usr/bin/python3 -c 'import dotenv; print("dotenv OK")'
test -c /dev/net/tun && echo 'TUN 可用'
nvidia-ctk cdi list | grep -F 'nvidia.com/gpu=all'
stat -c '%a %n' /data/share /data/share/podman-image
loginctl show-user "$(id -un)" -p Linger
```

确认输出包含 `rootless=true`、Compose 版本、`dotenv OK`、`TUN 可用` 和 `nvidia.com/gpu=all`，两个共享目录权限均为 `1777`。

- 缺少依赖或共享目录时，请联系管理员按[宿主机准备指南](docs/管理员操作.md)处理。
- 若显示 `Linger=no`，请管理员执行 `sudo loginctl enable-linger 用户名`，让用户服务在退出 SSH 后继续运行。

## 🚀 快速部署

**1. 在服务器上启动。** 确认自己的 `~/.ssh/authorized_keys` 已包含笔记本的 SSH 公钥。容器会复用这份授权名单。首次使用默认镜像时，直接运行以下命令即可。

服务器已备好 Ubuntu 和 v2rayA 的共享归档时，启动脚本会自动导入缺少的镜像，无需访问 Docker Hub。已有项目副本可从启动脚本这一步开始。

```bash
git clone https://github.com/CarlicZ/ubuntu24-ccnt.git
cd ubuntu24-ccnt
./scripts/start.sh
podman ps --format '{{.Names}}  {{.Status}}'
podman port v2raya-ccnt
```

确认 `ubuntu24-ccnt` 和 `v2raya-ccnt` 都显示 `Up`。两个端口均由 v2rayA 发布，实际分配结果写入 `.env`。如果只有 v2rayA 启动，请查看 [GPU 与 CDI 排障](docs/构建注意事项.md#启动时无法解析-nvidia-cdi-设备)。

**2. 在笔记本上登录。** 假设你的账号是 `alice@server`，分配到 `SSH_PORT=22001`、`V2RAYA_PANEL_PORT=22002`。换成自己的账号、服务器和端口，在两个终端分别执行。

```bash
# 终端一：通过宿主机登录 Ubuntu 容器
ssh -J alice@server -p 22001 alice@127.0.0.1

# 终端二：转发 v2rayA 面板，使用期间保持连接
ssh -N -L 127.0.0.1:12017:127.0.0.1:22002 alice@server
```

登录后执行 `sudo -n id -u`，输出 `0` 表示免密 sudo 可用。用 `nvidia-smi -L` 查看显卡。浏览器打开 <http://127.0.0.1:12017>，创建个人面板账号、导入节点并启用透明代理。

## AI 快速部署与管理

用能访问目标服务器的 Agent 打开项目目录，按需复制一条提示词。项目的 [AGENTS.md](AGENTS.md) 提供部署、排障和跨对话记录流程。

**普通用户**

> 请先读 AGENTS.md，检查我的账号是否满足部署条件，帮我启动个人容器，验证 SSH、免密 sudo 和 GPU，带我配置代理，并记录实际端口和配置。

**管理员**

> 请先读 AGENTS.md，盘点这台服务器的用户接入、GPU、Portainer 和 Cockpit，检查定时扫描，更新服务部署记录，列出异常和处理建议。

[管理员面板部署与管理](administrator/README.md) · [管理员操作](docs/管理员操作.md) · [服务入口与配置位置](docs/服务部署情况.md)

## 按需定制

有额外需求时，可以参考 [Compose 配置](docker-compose.yml) 和 [启动脚本](scripts/start.sh)，按自己的环境调整 GPU、数据盘挂载和网络设置。

<details>
<summary>镜像选择、端口和备份参数</summary>

镜像和端口可在项目根目录的 `.env` 中设置。已导出的同名 shell 变量优先。主机名和备份数量在运行对应脚本时传入。

| 变量 | 默认值 | 用途 |
| --- | --- | --- |
| `UBUNTU_IMAGE` | `docker.io/smcbaq/ubuntu24-ccnt:1.1` | 指定完整镜像标签。显式留空时从 Containerfile 构建 |
| `V2RAYA_IMAGE` | `docker.io/mzz2017/v2raya:latest` | 显式留空时从 Containerfile.v2raya 构建 |
| `CUDA_INSTALLER` | 构建时下载到 `downloads/` | 指定本地 CUDA 13.x 安装包，仅重建 Ubuntu 时使用 |
| `SSH_BIND_IP` | `127.0.0.1` | 宿主机的 SSH 监听地址 |
| `SSH_PORT`、`V2RAYA_PANEL_PORT` | 22001–22999 自动分配 | 可手动指定两个不同的空闲端口，范围 1024–65535 |
| `CONTAINER_HOSTNAME` | 宿主机名加 `container` | 例如 `CONTAINER_HOSTNAME=lab-gpu-01 ./scripts/start.sh` |
| `KEEP_BACKUPS` | `3` | 例如 `KEEP_BACKUPS=7 ./scripts/backup-images.sh` 保留 7 个备份日的归档 |

**共享镜像。** 启动时优先使用当前账号的本地镜像，其次从 `/data/share/podman-image/` 导入，两处都缺失时才从 Docker Hub 拉取。脚本会用本地镜像补齐缺失的归档，请由可信账号首次生成。

| 镜像 | 参与共享的标签 | 默认归档 |
| --- | --- | --- |
| Ubuntu | 版本号 | `ubuntu24-ccnt-1.1.tar` |
| v2rayA | `latest` 和版本号 | `v2raya-latest.tar` |

每个标签各存一份。Ubuntu 的 `latest`、其他仓库、个人快照和源码构建跳过共享目录。

**个人升级 v2rayA。** 共享的 `latest` 是生成归档时的快照。需要新版时，在宿主机用自己的账号执行 `podman pull docker.io/mzz2017/v2raya:latest`。下次创建容器优先用本地新版，已有共享归档由管理员按需更新。两个容器共享网络和用户命名空间，重建前先[备份 Ubuntu 的系统改动](docs/推荐实践.md#什么时候备份系统)和 `v2raya-config/`。

接入需要 Podman API 的面板时，在宿主机用自己的账号运行 `systemctl --user enable --now podman.socket`。备份会暂停 Ubuntu 并压平镜像，请安排在训练间隙。详见[路径映射与备份](docs/推荐实践.md#路径映射与备份)。

</details>

## 致谢

感谢 [v2rayA](https://github.com/v2rayA/v2rayA) 项目及其贡献者，让每位实验室成员都能通过网页管理自己的透明代理。

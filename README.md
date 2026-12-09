# ubuntu24-ccnt

在实验室服务器上，用自己的普通账号启动一套 Ubuntu 24.04 实验环境。你可以 SSH 登录、使用 GPU，也可以在容器里以 root 安装系统软件，无需宿主机 sudo 权限。

- **自己的 Ubuntu**：每个人独立管理系统软件。容器共享宿主机内核，真实 home 挂载到原路径，代码和数据在重建后仍可使用。
- **自己的网络代理**：配套的 v2rayA 和 Ubuntu 共享容器网络，可通过个人面板配置透明代理。默认只在宿主机回环地址开放 SSH 和面板。
- **方便迁移**：系统环境可备份为镜像，个人文件、SSH 主机密钥和代理配置单独保存。

## 第一次使用

宿主机需已配置 rootless Podman、podman-compose 和 NVIDIA CDI。准备好自己的 SSH 公钥授权，并向管理员确认可用的 SSH 和面板端口。在自己的项目副本中运行：

```bash
# 多人共用服务器时，换成分配给你的端口
printf 'SSH_PORT=22002\nPANEL_PORT=32002\n' >> .env
./scripts/start.sh
ssh -p 22002 "$(id -un)"@127.0.0.1
```

在宿主机打开 `http://127.0.0.1:32002` 管理代理。需要安装软件时，从宿主机运行 `podman exec -it --user 0 ubuntu24-ccnt bash`。容器里修改 home 文件会直接影响宿主机上的同一份文件。

使用 AI 部署时，请它按 [AGENTS.md](AGENTS.md) 执行。远程连接、复用备份镜像和故障排查见[构建注意事项](docs/构建注意事项.md)。

## 进阶使用

### 环境变量

镜像和端口可在项目根目录的 `.env` 中设置，每行写一个 `变量名=值`。自定义主机名和备份数量时，在运行对应脚本的 shell 中传入。

| 变量 | 默认值 | 用途 |
|---|---|---|
| `UBUNTU_IMAGE` | 留空 | 留空时按 Containerfile 构建 `localhost/ubuntu24-ccnt:base`。填写本地已有的完整镜像标签可跳过构建。已导出的同名 shell 变量优先于 `.env`。 |
| `SSH_BIND_IP` | `127.0.0.1` | SSH 在宿主机上监听的地址。需要内网直连时，填宿主机实际的内网 IP。 |
| `SSH_PORT` | `2222` | 宿主机的 SSH 入口端口，转发到容器的 22 端口。 |
| `PANEL_PORT` | `2017` | 宿主机的 v2rayA 面板端口，固定监听在回环地址。 |
| `CONTAINER_HOSTNAME` | 宿主机名后接 `container` | 传给启动脚本，设置 SSH 登录后看到的 Ubuntu 主机名。 |
| `KEEP_BACKUPS` | `3` | 传给备份脚本，设置保留的每日 Ubuntu 归档数；同日再次备份会覆盖当天归档。 |

例如，自定义主机名启动，或在备份时保留最近 7 个备份日：

```bash
CONTAINER_HOSTNAME=lab-gpu-01 ./scripts/start.sh
KEEP_BACKUPS=7 ./scripts/backup-images.sh
```

启动脚本会从当前宿主机账号读取 `LAB_USER`、`LAB_UID`、`LAB_GID` 和 `LAB_HOME`，用于初始化容器用户和挂载 home，无需手动填写。

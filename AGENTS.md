# AI 部署指南

目标是在使用者自己的 Linux 账号下部署 Ubuntu 和 v2rayA。所有 Podman 命令都在宿主机以该普通账号执行。下面按新用户首次部署排列。

1. **检查宿主机。** 用 `id`、`podman info`、`podman-compose version`、`nvidia-ctk cdi list` 检查账号、rootless 环境和 NVIDIA CDI。模板请求 `nvidia.com/gpu=all`，确认符合实验室分配。检查 `/dev/net/tun` 和脚本依赖 ssh-keygen、Python dotenv；备份还需 pv 和 flock。用 `podman ps -a` 检查同名实例。已有实例时先了解其可写层和备份，避免直接重建覆盖实验。每人使用独立工作副本。
2. **选择系统镜像和端口。** 启动脚本自动从 22001–22999 分配 SSH_PORT 和 V2RAYA_PANEL_PORT，实际值写入项目 .env。首次从源码构建时显式设置 UBUNTU_IMAGE=，启动脚本将按 Containerfile 构建基础镜像。要复用预装软件，先在当前账号下 podman load 或 pull，再填写完整 UBUNTU_IMAGE 标签。确认镜像来自预期来源。基础构建的软件以 Containerfile 为准，CUDA Toolkit 等后来装入快照的软件取决于所选镜像。
3. **初始化并登录。** 确认用户提供的客户端公钥列在其 home 的 .ssh/authorized_keys，保留已有条目，私钥留在客户端。运行 `./scripts/start.sh`。它根据当前账号设置用户名、UID/GID 和 home，准备每实例的 SSH 主机密钥；Ubuntu 的入口脚本创建或复用对应账号并启动 sshd。检查两个容器状态、`podman port v2raya-ccnt`，以用户身份验证 SSH、home 权限和 nvidia-smi。容器内 root 管理入口见 README。私有 home 以读写方式挂载。
4. **设置个人代理。** 让用户在自己的面板中设置管理账号、导入自己的节点并选择透明代理模式。远程使用 SSH 本地端口转发访问面板。保留回环绑定；Ubuntu 与 v2rayA 共用网络命名空间。用 Ubuntu 内的 `curl --noproxy '*' https://api.ipify.org` 和用户已知的节点出口对照，另测实验室内网。当前节点配置存于 v2raya-config/。凭据由用户在面板输入。
5. **设置备份。** 检查 scripts/backup-images.sh 的 dest 指向该用户可写且空间充足的备份盘；默认目录为 ~/backup_2/podman-images。按需运行 `KEEP_BACKUPS=3 ./scripts/backup-images.sh`。脚本短暂暂停 Ubuntu 创建快照，同日成功归档覆盖当天文件。记录输出标签；恢复时 podman load，设置 UBUNTU_IMAGE 并通过启动脚本创建实例。home、ubuntu24-ccnt-config/ssh/ 和 v2raya-config/ 单独备份。迁移同一实例保留主机密钥，给新用户部署则由脚本生成新密钥。

交付时记录实际镜像标签、SSH 和面板端口、已验证的功能及未通过的项目。提交前检查 Git 暂存清单，排除 .env、两个配置目录、密钥和镜像归档。

默认从 Docker Hub 使用 `docker.io/smcbaq/ubuntu24-ccnt:1.0` 和`docker.io/mzz2017/v2raya:latest`。首次启动可直接运行 `./scripts/start.sh`；显式设置 `UBUNTU_IMAGE=` 可切换到源码构建。

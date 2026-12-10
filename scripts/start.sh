#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
export LAB_USER=$(id -un) LAB_UID=$(id -u) LAB_GID=$(id -g)
export LAB_HOME=$(getent passwd "$LAB_UID" | cut -d: -f6)
export CONTAINER_HOSTNAME="${CONTAINER_HOSTNAME:-$(hostname)container}"
[[ $LAB_UID != 0 && -d $LAB_HOME ]]
linger=$(loginctl show-user "$LAB_USER" -p Linger --value 2>/dev/null) || linger=unknown
case "$linger" in
  yes) ;;
  no) printf 'linger 未开启。请联系管理员执行：sudo loginctl enable-linger %q\n' "$LAB_USER" >&2 ;;
  *) printf '无法查询 linger，请管理员检查 systemd-logind，并运行 loginctl show-user %q -p Linger。\n' "$LAB_USER" >&2 ;;
esac
install -d -m 700 ubuntu24-ccnt-config/ssh
for type in rsa ecdsa ed25519; do
  key="ubuntu24-ccnt-config/ssh/ssh_host_${type}_key"
  [[ -f $key ]] || ssh-keygen -q -t "$type" -N "" -f "$key"
done
# shell 设置优先于 .env，空字符串表示本地构建。
image_setting() {
  local name=$1 default=$2
  if [[ -v $name ]]; then
    printf '%s' "${!name}"
  else
    /usr/bin/python3 -c 'import sys; from dotenv import dotenv_values; print(dotenv_values(".env").get(sys.argv[1], sys.argv[2]) or "")' "$name" "$default"
  fi
}

ensure_image() {
  if podman image exists "$1"; then return 0; fi
  if [[ $1 == docker.io/* ]]; then
    podman pull "$1"
  else
    printf '本地找不到 %s，请先用 podman load 导入。\n' "$1" >&2
    return 1
  fi
}

UBUNTU_IMAGE=$(image_setting UBUNTU_IMAGE docker.io/smcbaq/ubuntu24-ccnt:1.1)
V2RAYA_IMAGE=$(image_setting V2RAYA_IMAGE docker.io/mzz2017/v2raya:latest)
if [[ -n $UBUNTU_IMAGE ]]; then
  ensure_image "$UBUNTU_IMAGE"
else
  installer=$(image_setting CUDA_INSTALLER "")
  cuda_deb=$(bash scripts/cuda-installer.sh "$installer")
  cuda_pkg=$(dpkg-deb -f "$cuda_deb" Package)
  [[ $cuda_pkg =~ ^cuda-repo-ubuntu2404-13-[0-9]+-local$ ]] || { echo "需要 Ubuntu 24.04 CUDA 13 本地仓库包" >&2; exit 1; }
  build_args=(--volume "$cuda_deb:/tmp/ccnt-cuda-local.deb:ro"
              --build-arg "CUDA_PACKAGE_VERSION=$(dpkg-deb -f "$cuda_deb" Version)")
  UBUNTU_IMAGE=localhost/ubuntu24-ccnt:base
  podman build "${build_args[@]}" -t "$UBUNTU_IMAGE" .
fi
if [[ -n $V2RAYA_IMAGE ]]; then
  ensure_image "$V2RAYA_IMAGE"
else
  V2RAYA_IMAGE=localhost/v2raya-ccnt:base
  podman build -f Containerfile.v2raya -t "$V2RAYA_IMAGE" .
fi
export CCNT_RESOLVED_V2RAYA_IMAGE="$V2RAYA_IMAGE"
export CCNT_RESOLVED_IMAGE="$UBUNTU_IMAGE"
# 同机项目共用 /tmp 目录 inode 的锁，直到 Compose 完成端口绑定。
exec 9</tmp
flock -x 9
port_pair=$(/usr/bin/python3 scripts/configure-ports.py)
read -r SSH_PORT V2RAYA_PANEL_PORT <<< "$port_pair"
export SSH_PORT V2RAYA_PANEL_PORT
printf 'SSH_PORT=%s V2RAYA_PANEL_PORT=%s（已写入 .env）\n' "$SSH_PORT" "$V2RAYA_PANEL_PORT"
podman-compose -p "exp-$LAB_UID" up -d
flock -u 9

#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
export LAB_USER=$(id -un) LAB_UID=$(id -u) LAB_GID=$(id -g)
export LAB_HOME=$(getent passwd "$LAB_UID" | cut -d: -f6)
export CONTAINER_HOSTNAME="${CONTAINER_HOSTNAME:-$(hostname)container}"
[[ $LAB_UID != 0 && -d $LAB_HOME ]]
install -d -m 700 ubuntu24-exp-config/ssh
for type in rsa ecdsa ed25519; do
  key="ubuntu24-exp-config/ssh/ssh_host_${type}_key"
  [[ -f $key ]] || ssh-keygen -q -t "$type" -N "" -f "$key"
done
# 使用 podman-compose 所用的 dotenv 语法，不执行 .env 中的 shell 代码。
if [[ ! -v UBUNTU_IMAGE ]]; then
  UBUNTU_IMAGE=$(/usr/bin/python3 -c 'from dotenv import dotenv_values; print(dotenv_values(".env").get("UBUNTU_IMAGE") or "")')
fi
export UBUNTU_IMAGE
if [[ -n $UBUNTU_IMAGE ]]; then
  if ! podman image exists "$UBUNTU_IMAGE"; then
    printf '当前用户的 Podman 中找不到 %s，请先用 podman load -i 导入对应归档。\n' "$UBUNTU_IMAGE" >&2
    exit 1
  fi
else
  podman build -t localhost/ubuntu24-exp:base .
fi
proxy='docker.io/mzz2017/v2raya@sha256:696548ca1cd1cc9fc9f047377a3b40e4d36bf93d42f70adc0855726bb352157c'
podman image exists "$proxy" || podman pull "$proxy"
podman tag "$proxy" localhost/v2raya-exp:latest
podman-compose -p "exp-$LAB_UID" up -d

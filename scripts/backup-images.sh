#!/usr/bin/env bash
set -euo pipefail
umask 077

dest="$HOME/backup_2/podman-images" # 备份镜像路径，自己设置
keep=${KEEP_BACKUPS:-3} # 每个镜像保留的标准命名归档数
if ! [[ $keep =~ ^[1-9][0-9]{0,8}$ ]]; then
  echo 'KEEP_BACKUPS 必须是 1 至 999999999 的整数' >&2
  exit 1
fi
command -v pv >/dev/null || { echo '请先安装 pv' >&2; exit 1; }
mkdir -p "$dest"
exec 9>"$dest/.backup-images.lock"
flock -n 9 || { echo '已有备份正在运行' >&2; exit 1; }
stamp=$(date +%Y%m%d)
image=ubuntu24-ccnt
file="$dest/$image-$stamp.tar"
ref="localhost/$image:$stamp"
printf '正在暂停 %s 并将当前文件系统压平为单层镜像…\n' "$image" >&2
podman commit --pause=true --squash "$image" "$ref"
if [[ $(podman image inspect --format '{{len .RootFS.Layers}}' "$ref") != 1 ]]; then
  echo '镜像压平验证失败，已停止导出。' >&2
  exit 1
fi
size=$(podman image inspect --format '{{.Size}}' "$ref")
printf '正在导出 %s（进度按镜像大小估算）\n' "$ref" >&2
podman save "$ref" | pv -pterb -s "$size" > "$file.part"
mv "$file.part" "$file"

# glob 按时间戳升序排列；仅清理标准名称的普通归档。
export LC_ALL=C
shopt -s nullglob
archives=()
for file in "$dest/$image-"*.tar; do
  name=${file##*/}
  if [[ -f $file && ! -L $file && $name =~ ^${image}-[0-9]{8}\.tar$ ]]; then
    archives+=("$file")
  fi
done
for ((i=0; i<${#archives[@]}-keep; i++)); do
  rm -- "${archives[i]}"
  printf '已删除旧归档 %s\n' "${archives[i]}"
done

printf 'Compose 的 .env 中填写：UBUNTU_IMAGE=localhost/ubuntu24-ccnt:%s\n' "$stamp"

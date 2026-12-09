#!/usr/bin/env bash
set -euo pipefail
# 由 start.sh 在项目根目录调用；标准输出仅返回安装包路径。
if [[ -n ${1:-} ]]; then
  realpath -e -- "$1"
  exit
fi
index=$(curl -fsSL --retry 3 https://developer.download.nvidia.com/compute/cuda/redist/)
version=$(grep -oE 'redistrib_13\.[0-9]+\.[0-9]+\.json' <<< "$index" | sed 's/redistrib_//;s/\.json$//' | sort -Vu | tail -1)
page="https://developer.nvidia.com/cuda-${version//./-}-download-archive?target_os=Linux&target_arch=x86_64&Distribution=Ubuntu&target_version=24.04&target_type=deb_local"
html=$(curl -fsSL --retry 3 "$page")
pattern='https://developer\.download\.nvidia\.com/compute/cuda/([^/]+)/local_installers/(cuda-repo-ubuntu2404-13-[0-9]+-local_[a-zA-Z0-9.+~-]+_amd64\.deb)'
if ! [[ $html =~ $pattern ]] || [[ ${BASH_REMATCH[1]} != "$version" ]]; then
  echo "无法解析 CUDA $version 安装包，请在 .env 指定 CUDA_INSTALLER。" >&2
  exit 1
fi
url=${BASH_REMATCH[0]}
mkdir -p downloads
file="$PWD/downloads/${url##*/}"
exec 8>"$file.lock"
flock 8
if [[ ! -f $file ]]; then
  curl -fL --retry 3 -C - "$url" -o "$file.part"
  dpkg-deb --info "$file.part" >/dev/null
  mv "$file.part" "$file"
fi
printf '%s\n' "$file"

#!/bin/sh
set -eu
# 本地构建可只读挂载 NVIDIA 本地仓库安装包；普通构建使用官方网络仓库。
if [ -f /tmp/ccnt-cuda-local.deb ]; then
    pkg=$(dpkg-deb -f /tmp/ccnt-cuda-local.deb Package)
    minor=${pkg#cuda-repo-ubuntu2404-}
    minor=${minor%-local}
    dpkg -i /tmp/ccnt-cuda-local.deb
    cp /var/"$pkg"/cuda-*-keyring.gpg /usr/share/keyrings/
else
    curl -fsSL --retry 3 https://developer.download.nvidia.com/compute/cuda/repos/ubuntu2404/x86_64/cuda-keyring_1.1-1_all.deb -o /tmp/cuda-keyring.deb
    dpkg -i /tmp/cuda-keyring.deb
    rm /tmp/cuda-keyring.deb
fi
apt-get -o Acquire::Retries=3 update
if [ ! -f /tmp/ccnt-cuda-local.deb ]; then
    toolkit=$(apt-cache pkgnames | grep -E '^cuda-toolkit-13-[0-9]+$' | sort -V | tail -1)
    minor=${toolkit#cuda-toolkit-}
fi
DEBIAN_FRONTEND=noninteractive apt-get -o Acquire::Retries=3 install -y --no-install-recommends "cuda-toolkit-$minor"
if [ -f /tmp/ccnt-cuda-local.deb ]; then
    dpkg --purge "$pkg"
fi
apt-get clean
rm -rf /var/lib/apt/lists/*

#!/bin/sh
set -eu
repo=https://pkgs.tailscale.com/stable/ubuntu
curl -fsSL --retry 3 "$repo/noble.noarmor.gpg" -o /usr/share/keyrings/tailscale-archive-keyring.gpg
printf '%s\n' "deb [signed-by=/usr/share/keyrings/tailscale-archive-keyring.gpg] $repo noble main" > /etc/apt/sources.list.d/tailscale.list
apt-get -o Acquire::Retries=3 update
DEBIAN_FRONTEND=noninteractive apt-get -o Acquire::Retries=3 install -y --no-install-recommends tailscale
apt-get clean
rm -rf /var/lib/apt/lists/*

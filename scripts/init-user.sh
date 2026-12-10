#!/usr/bin/env bash
set -euo pipefail
group=$(getent group "$LAB_GID" | cut -d: -f1) || {
  groupadd -g "$LAB_GID" "lab-$LAB_GID"
  group="lab-$LAB_GID"
}
existing=$(getent passwd "$LAB_UID" | cut -d: -f1) || existing=
if [[ -n $existing && $existing != "$LAB_USER" ]]; then
  usermod -l "$LAB_USER" "$existing"
fi
if id "$LAB_USER" >/dev/null 2>&1; then
  usermod -u "$LAB_UID" -g "$group" -d "$LAB_HOME" -s /bin/bash "$LAB_USER"
else
  useradd -M -u "$LAB_UID" -g "$group" -d "$LAB_HOME" -s /bin/bash "$LAB_USER"
fi
usermod -aG sudo "$LAB_USER"
mkdir -p /run/sshd
exec /usr/sbin/sshd -D -e -h /etc/lab-hostkeys/ssh_host_rsa_key -h /etc/lab-hostkeys/ssh_host_ecdsa_key -h /etc/lab-hostkeys/ssh_host_ed25519_key -o PermitRootLogin=no -o PasswordAuthentication=no -o KbdInteractiveAuthentication=no -o AuthorizedKeysFile=.ssh/authorized_keys

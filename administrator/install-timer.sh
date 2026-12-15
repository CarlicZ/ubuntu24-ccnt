#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
[[ $EUID == 0 ]] || { echo '请使用 sudo bash install-timer.sh' >&2; exit 1; }
[[ -f /var/lib/ccnt-portainer/bootstrap/server.crt ]] || {
  echo '请先用 start.py 初始化 Portainer。' >&2
  exit 1
}
dest=/opt/ccnt-portainer
install -d -m 0700 "$dest"
if [[ ! start.py -ef "$dest/start.py" ]]; then
  install -m 0600 start.py "$dest/start.py"
fi
install -m 0644 ccnt-portainer-scan.{service,timer} /etc/systemd/system/
systemctl daemon-reload
systemctl enable --now ccnt-portainer-scan.timer
systemctl list-timers ccnt-portainer-scan.timer

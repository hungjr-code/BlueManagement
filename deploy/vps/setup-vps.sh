#!/usr/bin/env bash
# Cài đặt VPS Ubuntu 24.04 lần đầu cho ClassManagement (chạy TRÊN VPS, bằng root).
# deploy.sh từ máy dev sẽ tự gọi tệp này ở lần deploy đầu (--lan-dau).
# Chạy tay: bash /opt/classmanagement/setup-vps.sh
set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
  echo "Phải chạy bằng root: sudo bash setup-vps.sh" >&2
  exit 1
fi

echo "== 1. Cập nhật hệ thống =="
apt-get update -y
DEBIAN_FRONTEND=noninteractive apt-get upgrade -y

echo "== 2. Docker + Compose plugin =="
apt-get install -y docker.io docker-compose-v2
systemctl enable --now docker

echo "== 3. Swap 2GB (VPS nhỏ vẫn đủ chỗ cho Postgres + app) =="
if ! swapon --show 2>/dev/null | grep -q '/swapfile'; then
  fallocate -l 2G /swapfile
  chmod 600 /swapfile
  mkswap /swapfile
  swapon /swapfile
  grep -q '^/swapfile' /etc/fstab || echo '/swapfile none swap sw 0 0' >> /etc/fstab
fi

echo "== 4. Tường lửa: chỉ SSH + HTTP/HTTPS =="
apt-get install -y ufw
ufw allow OpenSSH
ufw allow 80/tcp
ufw allow 443/tcp
ufw --force enable

echo "== 5. Cron sao lưu database hằng ngày 03:00 (giữ 14 bản gần nhất) =="
mkdir -p /opt/classmanagement/backups
if [ -f /opt/classmanagement/backup-db.sh ]; then
  chmod +x /opt/classmanagement/backup-db.sh
fi
(crontab -l 2>/dev/null | grep -v 'backup-db.sh' || true; \
 echo '0 3 * * * /opt/classmanagement/backup-db.sh >> /opt/classmanagement/backups/backup.log 2>&1') | crontab -

echo "== Xong. Kiểm tra: docker --version && docker compose version =="

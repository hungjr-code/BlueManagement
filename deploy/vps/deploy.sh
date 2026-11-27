#!/usr/bin/env bash
# Đưa ClassManagement lên VPS từ máy dev (Git Bash trên Windows).
#
#   bash deploy/vps/deploy.sh root@<IP-VPS>            # cập nhật bản mới
#   bash deploy/vps/deploy.sh root@<IP-VPS> --lan-dau  # lần đầu (cài Docker/swap/ufw trên VPS)
#
# Yêu cầu: SSH được vào VPS bằng khoá ~/.ssh/cm_vps, và VPS đã có /opt/classmanagement/.env
# (sao từ .env.example rồi điền). Xem README.md cùng thư mục.
set -euo pipefail

VPS="${1:?Cách dùng: bash deploy/vps/deploy.sh root@IP-VPS [--lan-dau]}"
LAN_DAU="${2:-}"
GOC_REPO="$(cd "$(dirname "$0")/../.." && pwd)"
SSH=(ssh -i "$HOME/.ssh/cm_vps" -o IdentitiesOnly=yes "$VPS")
SCP=(scp -i "$HOME/.ssh/cm_vps" -o IdentitiesOnly=yes)

cd "$GOC_REPO"

echo "== 1/5: Build image tại máy dev (context = gốc repo) =="
docker build -f deploy/render/Dockerfile -t bluemanagement:latest .

echo "== 2/5: Chép tệp cấu hình lên VPS =="
"${SSH[@]}" 'mkdir -p /opt/classmanagement'
"${SCP[@]}" deploy/vps/docker-compose.yml deploy/vps/Caddyfile deploy/vps/.env.example \
  deploy/vps/setup-vps.sh deploy/vps/backup-db.sh "$VPS:/opt/classmanagement/"

if [ "$LAN_DAU" = "--lan-dau" ]; then
  echo "== 3/5: Cài đặt VPS (chỉ lần đầu) =="
  "${SSH[@]}" 'bash /opt/classmanagement/setup-vps.sh'
else
  echo "== 3/5: Bỏ qua cài đặt VPS (không phải --lan-dau) =="
fi

echo "== 4/5: Chuyển image lên VPS (nén) =="
docker save bluemanagement:latest | gzip -1 | "${SSH[@]}" 'gunzip | docker load'

echo "== 5/5: Khởi động =="
"${SSH[@]}" 'cd /opt/classmanagement && docker compose up -d --remove-orphans && docker compose ps'

echo "== Xong. Kiểm tra: curl -s https://<tên-miền>/api/health =="

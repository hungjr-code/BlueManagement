#!/usr/bin/env bash
# Sao lưu database ClassManagement trên VPS (cron chạy 03:00 hằng ngày; giữ 14 bản gần nhất).
set -euo pipefail
THU_MUC=/opt/classmanagement/backups
mkdir -p "$THU_MUC"
NGAY=$(date +%F-%H%M)
docker exec cm-db pg_dump -U "${CM_DB_NGUOI_DUNG:-cm}" "${CM_DB_TEN:-classmanagement}" \
  | gzip > "$THU_MUC/cm-$NGAY.sql.gz"
ls -1t "$THU_MUC"/cm-*.sql.gz 2>/dev/null | tail -n +15 | xargs -r rm --
echo "Đã sao lưu: $THU_MUC/cm-$NGAY.sql.gz"

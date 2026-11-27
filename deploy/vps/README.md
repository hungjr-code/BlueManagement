# Chạy thật trên VPS Việt Nam (iNET Cloud VPS)

Thay cho Render+Supabase: một VPS chạy **cả app, database và HTTPS** — không ngủ đông, database
không bao giờ bị pause, khoá Data Protection nằm trên đĩa cố định (deploy lại không mất, giáo viên
không phải kết nối lại Google).

```
Internet -> Caddy (HTTPS Let's Encrypt, cổng 80/443) -> app:8080 (ASP.NET Core + giao diện)
                                                    -> db:5432 (Postgres 16, chỉ trong Docker)
```

## 0. Cần mua gì

- **iNET Cloud VPS** (KVM), hệ điều hành **Ubuntu 24.04**. Kích thước tối thiểu: 2 core / 2GB RAM /
  40GB SSD (Gói B) — thoải mái hơn với Gói C (4 core / 4GB). Băng thông không giới hạn, có 1 IPv4.
- KHÔNG chọn Web Hosting (PHP/OnePanel) — không chạy được .NET.
- Sau khi tạo VPS: ghi lại **IP** và đặt **mật khẩu root** (hoặc dùng SSH key).

## 1. Trỏ tên miền (làm trước, chờ phân giải xong)

Tại trang quản lý DNS của iNET: thêm bản ghi **A**: `@` (và `www`) -> **IP VPS**. Kiểm tra:
`nslookup ten-mien.vn` phải ra đúng IP.

## 2. Deploy lần đầu (làm cùng Hermes hoặc tự làm)

Từ máy dev (Git Bash), trong gốc repo:

```bash
# 2.1. Copy SSH key lên VPS (1 lần): đăng nhập bằng mật khẩu root rồi dán khoá công khai
ssh root@IP   # rồi trên VPS: mkdir -p ~/.ssh && echo '<nội dung ~/.ssh/cm_vps.pub>' >> ~/.ssh/authorized_keys

# 2.2. Tạo .env trên VPS từ .env.example rồi điền đủ (tên miền, mật khẩu DB, JWT key, admin...)
scp -i ~/.ssh/cm_vps deploy/vps/.env.example root@IP:/opt/classmanagement/.env
# (mở bằng nano để điền; mật khẩu DB chỉ dùng chữ+số)

# 2.3. Deploy lần đầu: cài VPS + copy cấu hình + chuyển image + chạy db
bash deploy/vps/deploy.sh root@IP --lan-dau

# 2.4. Nạp schema lần đầu (Production cố tình KHÔNG tự migrate).
#      Mở SSH tunnel tới Postgres rồi chạy dotnet-ef từ máy dev:
ssh -i ~/.ssh/cm_vps -N -L 15433:127.0.0.1:5433 root@IP &   # để chạy nền
cd backend/ClassManagement.Api
ConnectionStrings__MacDinh="Host=127.0.0.1;Port=15433;Database=classmanagement;Username=cm;Password=<CM_DB_MAT_KHAU>" \
  ~/.dotnet/dotnet dotnet-ef database update

# 2.5. Chạy app + Caddy rồi kiểm tra
ssh -i ~/.ssh/cm_vps root@IP 'cd /opt/classmanagement && docker compose up -d && docker compose ps'
curl -s https://ten-mien.vn/api/health   # canConnect:true, provider PostgreSQL
```

Route con phải trả giao diện: `curl -s https://ten-mien.vn/nhat-ky | head` (phải ra HTML, không 404).

## 3. Cập nhật bản mới

```bash
bash deploy/vps/deploy.sh root@IP
```

Build image tại máy dev rồi nén chuyển lên (không build trên VPS). Khoá Data Protection nằm trong
volume `khoa-bao-mat` nên **không mất** — giáo viên giữ nguyên kết nối Google.

## 4. Google thật (sau khi chạy được)

Theo `deploy/GOOGLE-AUTH.md`: khai 2 redirect URI (`https://ten-mien.vn/api/auth/google/callback`,
`https://ten-mien.vn/api/google-calendar/callback`), bật Calendar API + Drive API, rồi điền
`GOOGLE_CLIENT_ID` / `GOOGLE_CLIENT_SECRET` vào `.env` và `docker compose up -d` lại.

## 5. Sao lưu & khôi phục

- Tự động: cron 03:00 hằng ngày, `/opt/classmanagement/backups/cm-<ngày>.sql.gz`, giữ 14 bản.
- Khôi phục: `gunzip -c backups/cm-<ngày>.sql.gz | ssh root@IP 'docker exec -i cm-db psql -U cm classmanagement'`
- Nên thỉnh thoảng tải backup về máy: `scp root@IP:/opt/classmanagement/backups/*.gz .`

## 6. Khi có sự cố

- Xem log: `ssh root@IP 'cd /opt/classmanagement && docker compose logs --tail 100 caddy app'`
- Caddy không lấy được chứng chỉ: DNS chưa trỏ đúng, hoặc cổng 80/443 bị chặn (kiểm `ufw status`).
- App không lên: thường do DB chưa migrate (mục 2.4) — xem log app có chữ `DbSeeder`/`relation` không.
- Đổi tên miền: sửa `CM_TEN_MIEN` trong `.env` rồi `docker compose up -d caddy app`.

## 7. Chạy thử cục bộ trước khi lên VPS (không cần tên miền)

Toàn bộ stack chạy được ngay trên máy dev trước khi mua VPS. Trong `deploy/vps/`:

```bash
# .env cục bộ: CM_TEN_MIEN=localhost, CM_CONG_HTTP=8080, CM_CONG_HTTPS=8443,
#             CM_CONG_DB=15433 (để không đụng Postgres dev đang ở 5433)
docker compose up -d db          # Postgres test ở localhost:15433

# Nạp schema lần đầu (giống mục 2.4, chỉ khác cổng):
cd ../../backend/ClassManagement.Api
ConnectionStrings__MacDinh="Host=127.0.0.1;Port=15433;Database=classmanagement;Username=cm;Password=<CM_DB_MAT_KHAU>" \
  ~/.dotnet/dotnet dotnet-ef database update

cd ../../deploy/vps && docker compose up -d app caddy
curl -k https://localhost:8443/api/health     # canConnect:true, provider PostgreSQL
```

- Caddy tự cấp chứng chỉ **nội bộ** cho `localhost` nên phải dùng `curl -k` (trình duyệt sẽ
  cảnh báo chứng chỉ — bỏ qua là vào được).
- Lần chạy đầu app tự tạo tài khoản admin theo `CM_ADMIN_EMAIL` / `CM_ADMIN_MAT_KHAU` trong `.env`
  (log app có dòng "Đã tạo tài khoản admin đầu tiên").
- Dừng: `docker compose down` (giữ dữ liệu); xoá sạch cả database test: `docker compose down -v`.

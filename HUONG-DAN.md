# Kho Game – Hướng dẫn cài đặt Supabase

Làm 1 lần duy nhất, khoảng 5 phút.

## 1. Tạo project
1. Vào https://supabase.com → đăng ký / đăng nhập → **New project**.
2. Đặt tên (VD `kho-game`), đặt mật khẩu database (lưu lại), chọn Region **Southeast Asia (Singapore)** cho nhanh.
3. Chờ project khởi tạo xong (~1–2 phút).

## 2. Tạo bảng và kho ảnh
1. Menu trái → **SQL Editor** → **New query**.
2. Mở file `supabase-setup.sql`, chép toàn bộ, dán vào, bấm **Run**.
3. Thấy "Success. No rows returned" là được.

## 3. Tạo tài khoản đăng nhập cho bạn
1. Menu trái → **Authentication** → **Users** → **Add user** → **Create new user**.
2. Nhập email + mật khẩu, **tick "Auto Confirm User"** → Create.

## 4. Chặn người lạ đăng ký
**Authentication** → **Sign In / Providers** (hoặc *Settings*) → tắt **Allow new users to sign up** → Save.
Như vậy chỉ tài khoản bạn vừa tạo mới vào được kho.

## 5. Kết nối app
1. **Project Settings** → **API** (hoặc **API Keys**).
2. Chép **Project URL** và khoá **anon / publishable**.
3. Mở `config.js`, dán vào `url` và `anonKey`, lưu file.
   ⚠️ Không dùng khoá `service_role` / `secret`.

## 6. Dùng
Mở `index.html` bằng Chrome/Edge → đăng nhập → thêm game.

## Ghi chú
- Gói miễn phí: 500MB dữ liệu, 1GB ảnh.
- Project miễn phí bị **tạm dừng nếu 7 ngày không dùng**. Khi đó vào supabase.com → mở project → **Restore**, dữ liệu vẫn còn nguyên.
- Ảnh để ở bucket public: ai có đúng link ảnh thì xem được ảnh, nhưng không ai ngoài bạn xem được danh sách game, sửa hay xoá.
- Muốn mở app trên điện thoại / máy khác: đưa cả folder lên hosting tĩnh (GitHub Pages, Netlify, Cloudflare Pages) là dùng được ở mọi nơi.

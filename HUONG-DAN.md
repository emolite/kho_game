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

## 4. Cho người dùng đăng ký
**Authentication** → **Sign In / Providers** → bật **Allow new users to sign up** → Save.
- Người đăng ký chỉ xem game, nạp tiền và mua game. Họ không thêm/sửa/xoá được (do SQL chặn, không chỉ ẩn nút).
- Admin = tài khoản đang sở hữu game (tài khoản của bạn), được SQL tự gán.
- **Confirm email**: nếu bật, người đăng ký phải bấm link trong email. Email mặc định của Supabase chỉ gửi được vài mail/giờ, nhiều người đăng ký thì nên tắt Confirm email hoặc cấu hình SMTP riêng.
- **URL Configuration** → **Site URL**: đặt link Vercel của bạn để link xác nhận email trỏ đúng trang.

## Bán game (ví nạp tiền)
- Khi thêm/sửa game, nhập **Giá** cạnh link Download. Để trống = miễn phí, ai cũng tải được.
- Điền tài khoản ngân hàng vào `config.js` → `bank` (`id` = mã ngân hàng như `MB`, `VCB`; `account` = số tài khoản; `name` = tên chủ TK viết hoa không dấu).
- Người dùng: **Nạp tiền** → chọn 20K / 50K / 100K / 200K / 500K → **Tiếp tục** → trang mã QR (số tiền + nội dung đã điền sẵn).
- Ngay lúc đó bạn nhận **mail báo** (xem mục dưới). Vào **⋯ → Duyệt nạp tiền**, đối chiếu app ngân hàng (đúng số tiền + nội dung) rồi bấm **Duyệt** 2 lần.
- Số dư tự cộng. Người dùng **mua game bằng số dư, mở link ngay**, không cần bạn duyệt từng game.
- Mỗi người chỉ có 1 yêu cầu nạp đang chờ, nên không spam được mail của bạn.

## Mail báo khi có người nạp tiền (Resend, miễn phí 100 mail/ngày)
1. Vào https://resend.com → đăng ký **bằng chính email bạn muốn nhận thông báo**.
2. **API Keys** → **Create API Key** → quyền **Sending access** → copy key (bắt đầu bằng `re_`).
3. Supabase → **SQL Editor** → New query, dán và sửa 3 chỗ IN HOA rồi **Run**:
   ```sql
   insert into public.app_settings (key, value) values
     ('admin_email', 'EMAIL_DANG_KY_RESEND@gmail.com'),
     ('site_url',    'https://TEN-WEB.vercel.app')
   on conflict (key) do update set value = excluded.value;

   select vault.create_secret('re_DAN_KEY_VAO_DAY', 'resend_api_key');
   ```
4. Thử: đăng nhập 1 tài khoản user khác → nạp tiền → **Tiếp tục**. Vài giây sau mail tới (lần đầu nên xem cả mục Spam và bấm "Không phải spam").
- Key nằm trong Vault của Supabase, không ai đọc được qua web. Đừng dán key vào `config.js`.
- Không nhận được mail: Supabase → SQL Editor chạy `select * from net._http_response order by created desc limit 5;` để xem Resend trả lỗi gì.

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
- Ảnh để ở bucket public: ai có đúng link ảnh thì xem được ảnh. Danh sách game ai cũng xem được, nhưng chỉ bạn sửa / xoá được, và link tải chỉ hiện cho người đã mua.
- Muốn mở app trên điện thoại / máy khác: đưa cả folder lên hosting tĩnh (GitHub Pages, Netlify, Cloudflare Pages) là dùng được ở mọi nơi.

-- =====================================================================
--  KHO GAME - Supabase setup
--  Dán toàn bộ file này vào Supabase > SQL Editor > New query > Run
--  Chạy lại nhiều lần cũng không sao.
--
--  Vai trò:
--   • Admin  (bạn): thêm / sửa / xoá game, duyệt nạp tiền.
--   • User   (người đăng ký): nạp tiền vào ví, mua game bằng số dư (mở link ngay).
--   • Khách  (chưa đăng nhập): chỉ xem game.
--  Link tải nằm ở bảng riêng (game_downloads). Chỉ những người sau đọc được:
--  admin, user đã mua game đó, hoặc bất kỳ ai nếu game có giá 0đ.
--  Số dư = tổng nạp đã duyệt − tổng tiền đã mua, tính trên server (user không tự sửa được).
-- =====================================================================

-- ---------- Bảng thể loại ----------
create table if not exists public.genres (
  id         uuid primary key default gen_random_uuid(),
  owner      uuid not null default auth.uid() references auth.users on delete cascade,
  name       text not null,
  position   int  not null default 0,
  created_at timestamptz not null default now(),
  unique (owner, name)
);

-- ---------- Bảng game (công khai, KHÔNG chứa link tải) ----------
create table if not exists public.games (
  id           uuid primary key default gen_random_uuid(),
  owner        uuid not null default auth.uid() references auth.users on delete cascade,
  name         text not null,
  description  text  not null default '',
  genres       text[] not null default '{}',   -- tên thể loại
  images       text[] not null default '{}',   -- đường dẫn ảnh trong Storage, ảnh đầu = ảnh bìa
  links        jsonb not null default '[]',    -- [{ "label": "...", "url": "..." }]
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now()
);
alter table public.games add column if not exists price int not null default 0;  -- giá (VNĐ), 0 = miễn phí

-- ---------- Link tải (bảng riêng, có khoá) ----------
create table if not exists public.game_downloads (
  game_id uuid primary key references public.games on delete cascade,
  owner   uuid not null default auth.uid() references auth.users on delete cascade,
  url     text not null default ''
);

-- Chuyển link tải cũ từ games.download_url sang bảng mới rồi bỏ cột cũ
do $$
begin
  if exists (select 1 from information_schema.columns
             where table_schema = 'public' and table_name = 'games' and column_name = 'download_url') then
    insert into public.game_downloads (game_id, owner, url)
      select id, owner, download_url from public.games where coalesce(download_url, '') <> ''
      on conflict (game_id) do nothing;
    alter table public.games drop column download_url;
  end if;
end $$;

-- ---------- Admin ----------
create table if not exists public.admins (
  user_id uuid primary key references auth.users on delete cascade
);
-- Người đang sở hữu game / thể loại (là bạn) tự động thành admin
insert into public.admins (user_id)
  select owner from public.games union select owner from public.genres
  on conflict do nothing;

create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.admins where user_id = auth.uid());
$$;

-- ---------- Hồ sơ người dùng (để admin biết email ai nạp tiền) ----------
create table if not exists public.profiles (
  id         uuid primary key references auth.users on delete cascade,
  email      text,
  created_at timestamptz not null default now()
);
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, email) values (new.id, new.email) on conflict (id) do nothing;
  return new;
end $$;
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();
insert into public.profiles (id, email) select id, email from auth.users on conflict (id) do nothing;

-- ---------- Nạp tiền ----------
create table if not exists public.topups (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null default auth.uid() references auth.users on delete cascade,
  amount     int  not null check (amount in (20000, 50000, 100000, 200000, 500000)),
  code       text not null default '',          -- nội dung chuyển khoản, do server tạo
  status     text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  created_at timestamptz not null default now(),
  decided_at timestamptz
);
-- Mỗi user chỉ có 1 yêu cầu nạp đang chờ (chống spam mail)
create unique index if not exists topups_one_pending on public.topups (user_id) where status = 'pending';

create or replace function public.topup_defaults() returns trigger
language plpgsql as $$
begin
  new.code := 'KG' || upper(substr(replace(new.id::text, '-', ''), 1, 8));
  new.status := 'pending'; new.decided_at := null;
  return new;
end $$;
drop trigger if exists topup_defaults on public.topups;
create trigger topup_defaults before insert on public.topups
  for each row execute function public.topup_defaults();

-- ---------- Game đã mua ----------
create table if not exists public.purchases (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null references auth.users on delete cascade,
  game_id    uuid not null references public.games on delete cascade,
  price      int  not null,
  created_at timestamptz not null default now(),
  unique (user_id, game_id)
);

-- Bỏ bảng "unlocks" của bản trước (nếu đã chạy): quyền đã duyệt → chuyển thành đơn mua
do $$
begin
  if to_regclass('public.unlocks') is not null then
    insert into public.purchases (user_id, game_id, price, created_at)
      select u.user_id, u.game_id, g.price, u.created_at
      from public.unlocks u join public.games g on g.id = u.game_id
      where u.status = 'approved'
      on conflict do nothing;
    drop table public.unlocks;
  end if;
end $$;

-- ---------- Ví ----------
create or replace function public.balance_of(uid uuid) returns bigint
language sql stable security definer set search_path = public as $$
  select coalesce((select sum(amount) from public.topups where user_id = uid and status = 'approved'), 0)
       - coalesce((select sum(price)  from public.purchases where user_id = uid), 0);
$$;
create or replace function public.my_balance() returns bigint
language sql stable security definer set search_path = public as $$
  select public.balance_of(auth.uid());
$$;

-- Mua game: kiểm tra + trừ số dư trong 1 giao dịch trên server
create or replace function public.buy_game(gid uuid) returns bigint
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); p int; bal bigint;
begin
  if uid is null then raise exception 'Bạn cần đăng nhập'; end if;
  perform pg_advisory_xact_lock(hashtextextended(uid::text, 0));   -- chống bấm mua 2 lần cùng lúc
  select price into p from public.games where id = gid;
  if p is null then raise exception 'Không tìm thấy game'; end if;
  if exists (select 1 from public.purchases where user_id = uid and game_id = gid) then
    return public.balance_of(uid);
  end if;
  if p <= 0 then raise exception 'Game này miễn phí, không cần mua'; end if;
  bal := public.balance_of(uid);
  if bal < p then raise exception 'Số dư không đủ'; end if;
  insert into public.purchases (user_id, game_id, price) values (uid, gid, p);
  return bal - p;
end $$;

-- Ai được đọc link tải của 1 game: admin | game giá 0đ | user đã mua
create or replace function public.can_download(gid uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select public.is_admin()
      or exists (select 1 from public.games g where g.id = gid and g.price = 0)
      or exists (select 1 from public.purchases p where p.game_id = gid and p.user_id = auth.uid());
$$;

-- ---------- Cấp quyền ----------
grant usage on schema public to anon, authenticated;
grant select on public.genres, public.games, public.game_downloads to anon;
grant select, insert, update, delete on public.genres, public.games, public.game_downloads,
  public.topups, public.purchases, public.profiles to authenticated;
grant select on public.admins to authenticated;
revoke all on function public.balance_of(uuid) from public, anon, authenticated;
grant execute on function public.is_admin(), public.can_download(uuid) to anon, authenticated;
grant execute on function public.my_balance(), public.buy_game(uuid) to authenticated;

-- ---------- Bảo mật (RLS) ----------
alter table public.genres         enable row level security;
alter table public.games          enable row level security;
alter table public.game_downloads enable row level security;
alter table public.admins         enable row level security;
alter table public.profiles       enable row level security;
alter table public.topups         enable row level security;
alter table public.purchases      enable row level security;

-- dọn policy cũ
drop policy if exists "own genres" on public.genres;
drop policy if exists "own games"  on public.games;

-- genres & games: ai cũng xem được, chỉ admin được ghi
drop policy if exists "genres read" on public.genres;
create policy "genres read" on public.genres for select to anon, authenticated using (true);
drop policy if exists "genres admin write" on public.genres;
create policy "genres admin write" on public.genres for all to authenticated
  using (public.is_admin() and owner = auth.uid()) with check (public.is_admin() and owner = auth.uid());

drop policy if exists "games read" on public.games;
create policy "games read" on public.games for select to anon, authenticated using (true);
drop policy if exists "games admin write" on public.games;
create policy "games admin write" on public.games for all to authenticated
  using (public.is_admin() and owner = auth.uid()) with check (public.is_admin() and owner = auth.uid());

-- link tải
drop policy if exists "downloads read" on public.game_downloads;
create policy "downloads read" on public.game_downloads for select to anon, authenticated
  using (public.can_download(game_id));
drop policy if exists "downloads admin write" on public.game_downloads;
create policy "downloads admin write" on public.game_downloads for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

-- admins: mỗi người chỉ xem được dòng của mình (không ai tự thêm được)
drop policy if exists "admins self" on public.admins;
create policy "admins self" on public.admins for select to authenticated using (user_id = auth.uid());

-- profiles: xem của mình, admin xem tất cả
drop policy if exists "profiles read" on public.profiles;
create policy "profiles read" on public.profiles for select to authenticated
  using (id = auth.uid() or public.is_admin());

-- topups: user tạo yêu cầu / huỷ yêu cầu đang chờ; chỉ admin duyệt / từ chối
drop policy if exists "topups read" on public.topups;
create policy "topups read" on public.topups for select to authenticated
  using (user_id = auth.uid() or public.is_admin());
drop policy if exists "topups request" on public.topups;
create policy "topups request" on public.topups for insert to authenticated
  with check (user_id = auth.uid());
drop policy if exists "topups admin update" on public.topups;
create policy "topups admin update" on public.topups for update to authenticated
  using (public.is_admin()) with check (public.is_admin());
drop policy if exists "topups cancel" on public.topups;
create policy "topups cancel" on public.topups for delete to authenticated
  using (public.is_admin() or (user_id = auth.uid() and status = 'pending'));

-- purchases: chỉ tạo qua buy_game(); user xem của mình, admin xem / thu hồi
drop policy if exists "purchases read" on public.purchases;
create policy "purchases read" on public.purchases for select to authenticated
  using (user_id = auth.uid() or public.is_admin());
drop policy if exists "purchases admin" on public.purchases;
create policy "purchases admin" on public.purchases for delete to authenticated
  using (public.is_admin());

-- ---------- Mail báo admin khi có yêu cầu nạp (qua Resend) ----------
-- Cấu hình (email nhận, link web) để trong bảng riêng, không ai đọc được qua API.
create table if not exists public.app_settings (key text primary key, value text not null);
alter table public.app_settings enable row level security;   -- không có policy = API không đọc được
revoke all on public.app_settings from anon, authenticated;

create extension if not exists pg_net with schema extensions;

create or replace function public.notify_topup() returns trigger
language plpgsql security definer set search_path = public, extensions as $$
declare
  api_key text; to_email text; site text; uemail text; amt text; at_vn text; html text;
begin
  select decrypted_secret into api_key from vault.decrypted_secrets where name = 'resend_api_key' limit 1;
  select value into to_email from public.app_settings where key = 'admin_email';
  if api_key is null or to_email is null then return new; end if;     -- chưa cấu hình mail → bỏ qua
  select value into site from public.app_settings where key = 'site_url';
  select email into uemail from public.profiles where id = new.user_id;
  amt   := replace(to_char(new.amount, 'FM999,999,999'), ',', '.') || 'đ';
  at_vn := to_char(new.created_at at time zone 'Asia/Ho_Chi_Minh', 'HH24:MI DD/MM/YYYY');
  html := format($h$
<div style="background:#0a0710;padding:28px 12px;font-family:Segoe UI,Arial,sans-serif">
 <div style="max-width:460px;margin:0 auto;background:#161022;border:1px solid #3b2d5c;border-radius:16px;overflow:hidden">
  <div style="background:linear-gradient(135deg,#7c3aed,#a855f7,#d946ef);padding:18px 22px;color:#fff;font-weight:800;font-size:17px;letter-spacing:.5px">KHO GAME · Yêu cầu nạp tiền</div>
  <div style="padding:22px;color:#e9e4f5">
   <div style="font-size:13px;color:#9b90b6">Số tiền</div>
   <div style="font-size:34px;font-weight:800;color:#f0abfc;margin:2px 0 18px">%s</div>
   <table style="width:100%%;font-size:14px;border-collapse:collapse">
    <tr><td style="color:#9b90b6;padding:6px 0;width:120px">Người nạp</td><td style="color:#fff;font-weight:600">%s</td></tr>
    <tr><td style="color:#9b90b6;padding:6px 0">Nội dung CK</td><td style="color:#fff;font-weight:700;font-family:Consolas,monospace">%s</td></tr>
    <tr><td style="color:#9b90b6;padding:6px 0">Thời gian</td><td style="color:#fff">%s</td></tr>
   </table>
   <p style="font-size:13px;color:#9b90b6;line-height:1.6;margin:18px 0">Kiểm tra app ngân hàng: thấy khoản <b style="color:#fff">%s</b> với nội dung <b style="color:#fff">%s</b> thì bấm Duyệt.</p>
   %s
  </div>
 </div>
</div>$h$,
    amt, coalesce(uemail, '(không rõ)'), new.code, at_vn, amt, new.code,
    case when site is null then '' else format(
      '<a href="%s/#/admin/topups" style="display:block;text-align:center;background:linear-gradient(135deg,#7c3aed,#d946ef);color:#fff;text-decoration:none;font-weight:700;padding:13px;border-radius:10px">Mở trang duyệt</a>',
      rtrim(site, '/')) end);
  perform net.http_post(
    url     := 'https://api.resend.com/emails',
    headers := jsonb_build_object('Authorization', 'Bearer ' || api_key, 'Content-Type', 'application/json'),
    body    := jsonb_build_object(
      'from', 'Kho Game <onboarding@resend.dev>',
      'to', jsonb_build_array(to_email),
      'subject', 'Nạp ' || amt || ' · ' || coalesce(uemail, '') || ' · ' || new.code,
      'html', html));
  return new;
exception when others then
  return new;   -- lỗi gửi mail không được chặn việc tạo yêu cầu nạp
end $$;
drop trigger if exists notify_topup on public.topups;
create trigger notify_topup after insert on public.topups
  for each row execute function public.notify_topup();

-- ---------- Kho ảnh ----------
-- Bucket public: ai có link ảnh thì xem được ảnh. Chỉ admin được tải lên / xoá.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('game-images', 'game-images', true, 20971520,
        array['image/png','image/jpeg','image/gif','image/webp','image/avif','image/bmp'])
on conflict (id) do update
  set public = excluded.public,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "game-images insert own" on storage.objects;
create policy "game-images insert own" on storage.objects
  for insert to authenticated
  with check (bucket_id = 'game-images' and public.is_admin() and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "game-images update own" on storage.objects;
create policy "game-images update own" on storage.objects
  for update to authenticated
  using (bucket_id = 'game-images' and public.is_admin() and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "game-images delete own" on storage.objects;
create policy "game-images delete own" on storage.objects
  for delete to authenticated
  using (bucket_id = 'game-images' and public.is_admin() and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "game-images select own" on storage.objects;
create policy "game-images select own" on storage.objects
  for select to authenticated
  using (bucket_id = 'game-images' and (storage.foldername(name))[1] = auth.uid()::text);

-- =====================================================================
--  CẤU HÌNH MAIL (chạy RIÊNG 1 lần, sau khi đã chạy phần trên)
--  1. Tạo tài khoản https://resend.com bằng chính email bạn muốn nhận mail.
--  2. Resend > API Keys > Create API key (quyền "Sending access") > copy key (re_...).
--  3. Bỏ dấu "--" ở 3 lệnh dưới, điền thông tin của bạn rồi chạy:
--
-- insert into public.app_settings (key, value) values
--   ('admin_email', 'EMAIL_CUA_BAN@gmail.com'),        -- phải trùng email đăng ký Resend
--   ('site_url',    'https://TEN-WEB-CUA-BAN.vercel.app')
-- on conflict (key) do update set value = excluded.value;
--
-- select vault.create_secret('re_DAN_API_KEY_VAO_DAY', 'resend_api_key');
--
--  Đổi key sau này:  select vault.update_secret(
--    (select id from vault.secrets where name = 'resend_api_key'), 're_KEY_MOI');
-- =====================================================================

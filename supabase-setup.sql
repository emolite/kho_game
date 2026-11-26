-- =====================================================================
--  KHO GAME - Supabase setup
--  Dán toàn bộ file này vào Supabase > SQL Editor > New query > Run
--  Chạy lại nhiều lần cũng không sao.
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

-- ---------- Bảng game ----------
create table if not exists public.games (
  id           uuid primary key default gen_random_uuid(),
  owner        uuid not null default auth.uid() references auth.users on delete cascade,
  name         text not null,
  description  text  not null default '',
  download_url text  not null default '',
  genres       text[] not null default '{}',   -- tên thể loại
  images       text[] not null default '{}',   -- đường dẫn ảnh trong Storage, ảnh đầu = ảnh bìa
  links        jsonb not null default '[]',    -- [{ "label": "...", "url": "..." }]
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now()
);

-- ---------- Cấp quyền cho người đã đăng nhập (khách chưa đăng nhập: không có quyền) ----------
grant usage on schema public to authenticated;
grant select, insert, update, delete on public.genres to authenticated;
grant select, insert, update, delete on public.games  to authenticated;

-- ---------- Bảo mật: mỗi người chỉ thấy / sửa dữ liệu của mình ----------
alter table public.genres enable row level security;
alter table public.games  enable row level security;

drop policy if exists "own genres" on public.genres;
create policy "own genres" on public.genres
  for all to authenticated
  using (owner = auth.uid()) with check (owner = auth.uid());

drop policy if exists "own games" on public.games;
create policy "own games" on public.games
  for all to authenticated
  using (owner = auth.uid()) with check (owner = auth.uid());

-- ---------- Kho ảnh ----------
-- Bucket public: ai có link ảnh thì xem được ảnh (ảnh game, không nhạy cảm),
-- nhưng chỉ chủ tài khoản mới được tải lên / xoá.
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
  with check (bucket_id = 'game-images' and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "game-images update own" on storage.objects;
create policy "game-images update own" on storage.objects
  for update to authenticated
  using (bucket_id = 'game-images' and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "game-images delete own" on storage.objects;
create policy "game-images delete own" on storage.objects
  for delete to authenticated
  using (bucket_id = 'game-images' and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "game-images select own" on storage.objects;
create policy "game-images select own" on storage.objects
  for select to authenticated
  using (bucket_id = 'game-images' and (storage.foldername(name))[1] = auth.uid()::text);

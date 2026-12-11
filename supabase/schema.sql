-- ÇAKIR bulut şeması (Supabase / Postgres)
-- Supabase panelinde: SQL Editor → New query → bu dosyanın tamamını yapıştır → Run.
-- Tekrar çalıştırmak güvenlidir (var olanları atlar / günceller).
--
-- Roller:
--   * İlk kayıt olan kullanıcı otomatik olarak ADMIN olur.
--   * Admin herkesi görür, komut gönderir, rol verir, hesabı dondurur.
--   * Normal kullanıcı sadece kendi verisini görür ve kendisine gelen komutları okur.

-- ---------------------------------------------------------------------------
-- Tablolar
-- ---------------------------------------------------------------------------

create table if not exists public.profiles (
  id          uuid primary key references auth.users (id) on delete cascade,
  email       text,
  name        text not null default '',
  role        text not null default 'user' check (role in ('user', 'admin')),
  disabled    boolean not null default false,
  admin_note  text not null default '',
  created_at  timestamptz not null default now(),
  last_seen   timestamptz,
  stats       jsonb not null default '{}'::jsonb,   -- uygulamanın gönderdiği özet (soru, süre, hedef...)
  stats_at    timestamptz
);

-- Uygulama oturumları: her açılış bir satır, açık kaldıkça last_ping ilerler.
create table if not exists public.app_sessions (
  id          bigint generated always as identity primary key,
  user_id     uuid not null references public.profiles (id) on delete cascade,
  started_at  timestamptz not null default now(),
  last_ping   timestamptz not null default now(),
  active_sec  integer not null default 0,           -- ekran açıkken geçen süre
  platform    text not null default ''
);
create index if not exists app_sessions_user_time on public.app_sessions (user_id, started_at desc);

-- Etkinlik akışı: görev bitti, soru girildi, deneme eklendi...
create table if not exists public.activity (
  id          bigint generated always as identity primary key,
  user_id     uuid not null references public.profiles (id) on delete cascade,
  at          timestamptz not null default now(),
  kind        text not null,
  title       text not null default '',
  minutes     integer not null default 0,
  questions   integer not null default 0,
  correct     integer not null default 0,
  wrong       integer not null default 0,
  subject     text,
  meta        jsonb not null default '{}'::jsonb
);
create index if not exists activity_user_time on public.activity (user_id, at desc);
create index if not exists activity_time on public.activity (at desc);

-- Admin komutları. target boşsa herkese gider.
create table if not exists public.commands (
  id          bigint generated always as identity primary key,
  created_by  uuid references public.profiles (id) on delete set null default auth.uid(),
  created_at  timestamptz not null default now(),
  target      uuid references public.profiles (id) on delete cascade,
  kind        text not null check (kind in ('message', 'task', 'homework', 'goal')),
  title       text not null default '',
  body        text not null default '',
  minutes     integer not null default 0,
  questions   integer not null default 0,
  subject     text,
  due         date,
  important   boolean not null default false,
  active      boolean not null default true
);
create index if not exists commands_target on public.commands (target, created_at desc);

-- Kullanıcının komuta verdiği cevap: gördü / yaptı.
create table if not exists public.command_receipts (
  command_id  bigint not null references public.commands (id) on delete cascade,
  user_id     uuid not null references public.profiles (id) on delete cascade,
  status      text not null default 'seen' check (status in ('seen', 'done')),
  seen_at     timestamptz not null default now(),
  done_at     timestamptz,
  minutes     integer not null default 0,
  questions   integer not null default 0,
  reply       text not null default '',
  primary key (command_id, user_id)
);

-- Kullanıcının kendi tam yedeği (sadece kendisi okur).
create table if not exists public.backups (
  user_id     uuid primary key references public.profiles (id) on delete cascade,
  updated_at  timestamptz not null default now(),
  data        jsonb not null
);

-- ---------------------------------------------------------------------------
-- Yardımcı fonksiyonlar
-- ---------------------------------------------------------------------------

create or replace function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.profiles
    where id = auth.uid() and role = 'admin' and not disabled
  );
$$;

-- Yeni kayıtta profil aç. Hiç admin yoksa ilk kullanıcı admin olur.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles (id, email, name, role)
  values (
    new.id,
    new.email,
    coalesce(new.raw_user_meta_data ->> 'name', ''),
    case when exists (select 1 from public.profiles where role = 'admin') then 'user' else 'admin' end
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- Kullanıcı kendi rolünü, dondurma durumunu ve admin notunu değiştiremez.
-- Admin kendi admin rolünü kaldıramaz (panelden kilitlenmemek için).
create or replace function public.protect_profile()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.is_admin() then
    new.role := old.role;
    new.disabled := old.disabled;
    new.admin_note := old.admin_note;
  elsif new.id = auth.uid() then
    new.role := old.role;
    new.disabled := old.disabled;
  end if;
  new.email := old.email;
  return new;
end;
$$;

drop trigger if exists protect_profile on public.profiles;
create trigger protect_profile
  before update on public.profiles
  for each row execute function public.protect_profile();

-- Oturum başlat: yeni satır açar, id döner.
create or replace function public.start_session(p_platform text default '')
returns bigint
language plpgsql
security invoker
set search_path = public
as $$
declare sid bigint;
begin
  insert into public.app_sessions (user_id, platform)
  values (auth.uid(), coalesce(p_platform, ''))
  returning id into sid;
  update public.profiles set last_seen = now() where id = auth.uid();
  return sid;
end;
$$;

-- Nabız: uygulama açıkken dakikada bir. Saat sunucudan alınır.
create or replace function public.ping(p_session bigint, p_active_sec integer default 60)
returns void
language plpgsql
security invoker
set search_path = public
as $$
begin
  update public.app_sessions
     set last_ping = now(),
         active_sec = active_sec + greatest(0, least(coalesce(p_active_sec, 0), 300))
   where id = p_session and user_id = auth.uid();
  update public.profiles set last_seen = now() where id = auth.uid();
end;
$$;

-- ---------------------------------------------------------------------------
-- Güvenlik (Row Level Security)
-- ---------------------------------------------------------------------------

alter table public.profiles         enable row level security;
alter table public.app_sessions     enable row level security;
alter table public.activity         enable row level security;
alter table public.commands         enable row level security;
alter table public.command_receipts enable row level security;
alter table public.backups          enable row level security;

drop policy if exists profiles_select on public.profiles;
create policy profiles_select on public.profiles for select
  using (id = auth.uid() or public.is_admin());
drop policy if exists profiles_update on public.profiles;
create policy profiles_update on public.profiles for update
  using (id = auth.uid() or public.is_admin());
drop policy if exists profiles_delete on public.profiles;
create policy profiles_delete on public.profiles for delete
  using (public.is_admin() and id <> auth.uid());

drop policy if exists sessions_select on public.app_sessions;
create policy sessions_select on public.app_sessions for select
  using (user_id = auth.uid() or public.is_admin());
drop policy if exists sessions_insert on public.app_sessions;
create policy sessions_insert on public.app_sessions for insert
  with check (user_id = auth.uid());
drop policy if exists sessions_update on public.app_sessions;
create policy sessions_update on public.app_sessions for update
  using (user_id = auth.uid());

drop policy if exists activity_select on public.activity;
create policy activity_select on public.activity for select
  using (user_id = auth.uid() or public.is_admin());
drop policy if exists activity_insert on public.activity;
create policy activity_insert on public.activity for insert
  with check (user_id = auth.uid());

drop policy if exists commands_select on public.commands;
create policy commands_select on public.commands for select
  using (public.is_admin() or (active and (target is null or target = auth.uid())));
drop policy if exists commands_admin on public.commands;
create policy commands_admin on public.commands for all
  using (public.is_admin()) with check (public.is_admin());

drop policy if exists receipts_select on public.command_receipts;
create policy receipts_select on public.command_receipts for select
  using (user_id = auth.uid() or public.is_admin());
drop policy if exists receipts_insert on public.command_receipts;
create policy receipts_insert on public.command_receipts for insert
  with check (user_id = auth.uid());
drop policy if exists receipts_update on public.command_receipts;
create policy receipts_update on public.command_receipts for update
  using (user_id = auth.uid());

drop policy if exists backups_own on public.backups;
create policy backups_own on public.backups for all
  using (user_id = auth.uid()) with check (user_id = auth.uid());

grant execute on function public.start_session(text) to authenticated;
grant execute on function public.ping(bigint, integer) to authenticated;
grant execute on function public.is_admin() to authenticated;

-- Tablo izinleri: "Grant API access to new tables automatically" kapalı olsa da
-- giriş yapmış kullanıcılar tablolara ulaşabilsin. Kimin neyi göreceğini yukarıdaki RLS kuralları belirler.
grant usage on schema public to authenticated;
grant select, insert, update, delete on
  public.profiles, public.app_sessions, public.activity,
  public.commands, public.command_receipts, public.backups
  to authenticated;
revoke all on
  public.profiles, public.app_sessions, public.activity,
  public.commands, public.command_receipts, public.backups
  from anon;

-- ---------------------------------------------------------------------------
-- Otomatik çalışma takibi (supabase/002_otomatik_takip.sql ile aynı)
-- ---------------------------------------------------------------------------

create table if not exists public.ingest_tokens (
  user_id    uuid primary key references public.profiles(id) on delete cascade,
  token      text not null unique,
  created_at timestamptz not null default now()
);

create table if not exists public.app_events (
  id      bigserial primary key,
  user_id uuid not null references public.profiles(id) on delete cascade,
  app     text not null,
  kind    text not null check (kind in ('open', 'close')),
  at      timestamptz not null default now()
);
create index if not exists app_events_user_at on public.app_events (user_id, at desc);

alter table public.ingest_tokens enable row level security;
alter table public.app_events enable row level security;

drop policy if exists ingest_tokens_own on public.ingest_tokens;
create policy ingest_tokens_own on public.ingest_tokens for select
  using (user_id = auth.uid());

drop policy if exists app_events_select on public.app_events;
create policy app_events_select on public.app_events for select
  using (user_id = auth.uid() or public.is_admin());
drop policy if exists app_events_delete on public.app_events;
create policy app_events_delete on public.app_events for delete
  using (user_id = auth.uid());

-- Kendi bağlantı kodunu verir; yoksa (ya da p_rotate ise) yenisini üretir.
create or replace function public.my_ingest_token(p_rotate boolean default false)
returns text language plpgsql security definer set search_path = public as $$
declare t text;
begin
  if auth.uid() is null then
    raise exception 'Giriş gerekli';
  end if;
  if not p_rotate then
    select token into t from public.ingest_tokens where user_id = auth.uid();
    if t is not null then return t; end if;
  end if;
  t := replace(gen_random_uuid()::text, '-', '');
  insert into public.ingest_tokens (user_id, token) values (auth.uid(), t)
    on conflict (user_id) do update set token = excluded.token, created_at = now();
  return t;
end $$;

-- Kısayolların çağırdığı fonksiyon. Giriş gerektirmez; kod yanlışsa reddeder.
create or replace function public.log_app_event(p_token text, p_app text, p_kind text)
returns text language plpgsql security definer set search_path = public as $$
declare
  uid uuid;
  k text := lower(trim(coalesce(p_kind, '')));
  a text := left(trim(coalesce(p_app, '')), 40);
begin
  select t.user_id into uid
    from public.ingest_tokens t join public.profiles p on p.id = t.user_id
   where t.token = trim(coalesce(p_token, '')) and not p.disabled;
  if uid is null then
    raise exception 'Bağlantı kodu geçersiz' using errcode = '28000';
  end if;
  if k in ('açıldı', 'acildi', 'opened') then k := 'open'; end if;
  if k in ('kapandı', 'kapandi', 'closed') then k := 'close'; end if;
  if k not in ('open', 'close') then
    raise exception 'p_kind open ya da close olmalı';
  end if;
  if a = '' then
    raise exception 'p_app boş olamaz';
  end if;
  if (select count(*) from public.app_events where user_id = uid and at > now() - interval '1 day') >= 2000 then
    raise exception 'Günlük kayıt sınırı doldu';
  end if;
  insert into public.app_events (user_id, app, kind) values (uid, a, k);
  return 'ok';
end $$;

revoke all on function public.my_ingest_token(boolean) from public, anon;
grant execute on function public.my_ingest_token(boolean) to authenticated;
revoke all on function public.log_app_event(text, text, text) from public;
grant execute on function public.log_app_event(text, text, text) to anon, authenticated;

grant select on public.ingest_tokens to authenticated;
grant select, delete on public.app_events to authenticated;
revoke all on public.ingest_tokens, public.app_events from anon;

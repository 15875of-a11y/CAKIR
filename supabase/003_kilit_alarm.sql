-- Bu dosya tek başına yeterli: önce otomatik takip (bağlantı kodu) kısmı, sonra kilit ve alarm.

-- ÇAKIR • Otomatik çalışma takibi (iPad Kısayollar otomasyonu)
-- Supabase → SQL Editor'e yapıştırıp Run. Tekrar çalıştırmak güvenlidir.
--
-- Kısayollar, bir uygulama (ör. Notes+) açılınca/kapanınca log_app_event'i çağırır.
-- Kim olduğunu kişisel bağlantı kodundan (ingest_tokens) anlar; şifre gerekmez.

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

-- ===========================================================================

-- ÇAKIR • Kilit modu ve çalışma alarmı (iPhone/iPad Kısayollar)
-- Bağlantı kodu yukarıdaki otomatik takip kısmından gelir.
-- Supabase → SQL Editor'e yapıştırıp Run. Tekrar çalıştırmak güvenlidir.
--
-- Uygulama günün durumunu profiles.stats içine yazar:
--   gd: gün (YYYY-AA-GG)  gl: kilit açık mı  gx: kalan görev  gm: kalan dakika
--   am: bugünkü alarm (dakika, -1 yok)  so: bugün "oturuyorum" dendi mi
-- Kısayollar bu iki fonksiyonu bağlantı koduyla çağırır; şifre gerekmez.

create or replace function public._cakir_stats(p_token text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare st jsonb;
begin
  select p.stats into st
    from public.ingest_tokens t join public.profiles p on p.id = t.user_id
   where t.token = trim(coalesce(p_token, '')) and not p.disabled;
  if st is null then
    raise exception 'Bağlantı kodu geçersiz' using errcode = '28000';
  end if;
  return st;
end $$;

-- Kilit: 'KILITLI - ...' ya da 'ACIK - ...'
create or replace function public.cakir_kilit(p_token text)
returns text language plpgsql security definer set search_path = public as $$
declare
  st jsonb := public._cakir_stats(p_token);
  bugun text := to_char(now() at time zone 'Europe/Istanbul', 'YYYY-MM-DD');
  kalan int := coalesce((st->>'gx')::int, 0);
  dk int := coalesce((st->>'gm')::int, 0);
begin
  if coalesce((st->>'gl')::boolean, false) is not true then
    return 'ACIK - Kilit modu kapalı';
  end if;
  if coalesce(st->>'gd', '') <> bugun then
    return 'KILITLI - Bugünü başlatmak için önce Çakır''ı aç';
  end if;
  if kalan > 0 then
    return 'KILITLI - ' || kalan || ' iş kaldı' ||
      case when dk > 0 then ' (~' || dk || ' dk)' else '' end ||
      '. Bitirmeden bu uygulama yok!';
  end if;
  return 'ACIK - Bugünü bitirdin, keyfini çıkar';
end $$;

-- Alarm: 'BEKLIYOR' (çalmaya devam), 'OTURDU', 'ERKEN' (saati gelmedi) ya da 'YOK'
-- Uygulama günün alarm saatlerini (als: dakika listesi) ve en son "oturuyorum"
-- anını (sm) yazar. O an çalması gereken alarm, saati gelmiş en son alarmdır.
create or replace function public.cakir_alarm(p_token text)
returns text language plpgsql security definer set search_path = public as $$
declare
  st jsonb := public._cakir_stats(p_token);
  bugun text := to_char(now() at time zone 'Europe/Istanbul', 'YYYY-MM-DD');
  am int := coalesce((st->>'am')::int, -1);
  sm int := coalesce((st->>'sm')::int, -1);
  simdi int := extract(hour from now() at time zone 'Europe/Istanbul')::int * 60
             + extract(minute from now() at time zone 'Europe/Istanbul')::int;
  cur int;
begin
  if coalesce(st->>'gd', '') <> bugun then
    return 'BEKLIYOR'; -- bugün uygulama hiç açılmadı
  end if;
  if jsonb_typeof(st->'als') = 'array' then
    if jsonb_array_length(st->'als') = 0 then
      return 'YOK';
    end if;
    select max(v::int) into cur from jsonb_array_elements_text(st->'als') v where v::int <= simdi + 5;
    if cur is null then
      return 'ERKEN';
    end if;
    if sm >= cur - 30 then
      return 'OTURDU';
    end if;
    if simdi >= cur + 120 then
      return 'YOK';
    end if;
    return 'BEKLIYOR';
  end if;
  -- eski uygulama sürümü
  if coalesce((st->>'so')::boolean, false) then
    return 'OTURDU';
  end if;
  if am < 0 then
    return 'YOK';
  end if;
  if simdi < am - 5 then
    return 'ERKEN';
  end if;
  return 'BEKLIYOR';
end $$;

-- Saat uygulaması için bugünün alarmları: her satır "SS:DD | etiket".
-- Kısayollar sabah bunu alıp her satır için "Alarm Oluştur" çalıştırır.
create or replace function public.cakir_alarm_listesi(p_token text)
returns text language plpgsql security definer set search_path = public as $$
declare
  st jsonb := public._cakir_stats(p_token);
  bugun text := to_char(now() at time zone 'Europe/Istanbul', 'YYYY-MM-DD');
  gun jsonb := st->'alw'->bugun;
  sonuc text;
begin
  if gun is null or jsonb_typeof(gun) <> 'array' then
    return '';
  end if;
  select string_agg(
           lpad(((e->>0)::int / 60)::text, 2, '0') || ':' || lpad(((e->>0)::int % 60)::text, 2, '0')
           || ' | ' || coalesce(e->>1, 'Çakır'),
           E'\n' order by (e->>0)::int)
    into sonuc
    from jsonb_array_elements(gun) e;
  return coalesce(sonuc, '');
end $$;

revoke all on function public._cakir_stats(text) from public, anon, authenticated;
revoke all on function public.cakir_kilit(text) from public;
revoke all on function public.cakir_alarm(text) from public;
grant execute on function public.cakir_kilit(text) to anon, authenticated;
grant execute on function public.cakir_alarm(text) to anon, authenticated;
revoke all on function public.cakir_alarm_listesi(text) from public;
grant execute on function public.cakir_alarm_listesi(text) to anon, authenticated;

-- ÇAKIR • Kilit modu ve çalışma alarmı (iPhone/iPad Kısayollar)
-- Önce 002_otomatik_takip.sql çalışmış olmalı (bağlantı kodu oradan gelir).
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
create or replace function public.cakir_alarm(p_token text)
returns text language plpgsql security definer set search_path = public as $$
declare
  st jsonb := public._cakir_stats(p_token);
  bugun text := to_char(now() at time zone 'Europe/Istanbul', 'YYYY-MM-DD');
  am int := coalesce((st->>'am')::int, -1);
  simdi int := extract(hour from now() at time zone 'Europe/Istanbul')::int * 60
             + extract(minute from now() at time zone 'Europe/Istanbul')::int;
begin
  if coalesce(st->>'gd', '') = bugun and coalesce((st->>'so')::boolean, false) then
    return 'OTURDU';
  end if;
  if am < 0 and coalesce(st->>'gd', '') = bugun then
    return 'YOK';
  end if;
  if coalesce(st->>'gd', '') = bugun and simdi < am - 5 then
    return 'ERKEN';
  end if;
  return 'BEKLIYOR';
end $$;

revoke all on function public._cakir_stats(text) from public, anon, authenticated;
revoke all on function public.cakir_kilit(text) from public;
revoke all on function public.cakir_alarm(text) from public;
grant execute on function public.cakir_kilit(text) to anon, authenticated;
grant execute on function public.cakir_alarm(text) to anon, authenticated;

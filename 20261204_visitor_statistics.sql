-- Statistik browser pengunjung: maksimal satu hit per browser per hari (Asia/Jakarta).
-- Tidak menyimpan nama, email, alamat IP, atau riwayat halaman.
begin;
create table if not exists public.solo_visitor_days (
 visitor_id uuid not null,
 visit_date date not null default ((now() at time zone 'Asia/Jakarta')::date),
 first_seen timestamptz not null default now(),
 primary key(visitor_id,visit_date)
);
create index if not exists solo_visitor_days_date_idx on public.solo_visitor_days(visit_date);
alter table public.solo_visitor_days enable row level security;
revoke all on public.solo_visitor_days from public,anon,authenticated;
create or replace function public.solo_visitor_statistics(p_visitor_id uuid default null) returns jsonb
language plpgsql security definer set search_path='' as $$
declare today date := (now() at time zone 'Asia/Jakarta')::date; result jsonb;
begin
 if p_visitor_id is not null then
  insert into public.solo_visitor_days(visitor_id,visit_date) values(p_visitor_id,today)
  on conflict(visitor_id,visit_date) do nothing;
 end if;
 select jsonb_build_object(
  'today',count(distinct visitor_id) filter(where visit_date=today),
  'week',count(distinct visitor_id) filter(where visit_date>=date_trunc('week',today::timestamp)::date and visit_date<=today),
  'month',count(distinct visitor_id) filter(where visit_date>=date_trunc('month',today::timestamp)::date and visit_date<=today),
  'year',count(distinct visitor_id) filter(where visit_date>=date_trunc('year',today::timestamp)::date and visit_date<=today),
  'total',count(distinct visitor_id),
  'timezone','Asia/Jakarta') into result
 from public.solo_visitor_days;
 return result;
end $$;
revoke all on function public.solo_visitor_statistics(uuid) from public;
grant execute on function public.solo_visitor_statistics(uuid) to anon,authenticated;
notify pgrst,'reload schema';
commit;

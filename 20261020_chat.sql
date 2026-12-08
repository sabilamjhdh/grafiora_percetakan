begin;
create table if not exists public.solo_messages (
 id uuid primary key default gen_random_uuid(),
 customer_id uuid not null references public.profiles(id),
 sender_id uuid not null default auth.uid() references public.profiles(id),
 body text not null check(length(trim(body)) between 1 and 2000),
 created_at timestamptz not null default now()
);
create index if not exists solo_messages_customer_time on public.solo_messages(customer_id,created_at);
alter table public.solo_messages enable row level security;
revoke all on public.solo_messages from anon,authenticated;
grant select on public.solo_messages to authenticated;
grant insert(customer_id,body) on public.solo_messages to authenticated;
drop policy if exists solo_chat_read on public.solo_messages;
create policy solo_chat_read on public.solo_messages for select to authenticated
 using(public.solo_role()='admin' or (public.solo_role()='customer' and customer_id=auth.uid()));
drop policy if exists solo_chat_send on public.solo_messages;
create policy solo_chat_send on public.solo_messages for insert to authenticated
 with check(sender_id=auth.uid() and (
  (public.solo_role()='customer' and customer_id=auth.uid()) or
  (public.solo_role()='admin' and exists(select 1 from public.profiles p where p.id=customer_id and p.role='customer' and p.status='aktif'))
 ));
notify pgrst, 'reload schema';
commit;

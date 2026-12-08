-- Disable only automatic stock deductions, preserving stock and usage history.
drop trigger if exists solo_auto_consume_materials on public.pesanan;
drop function if exists public.solo_consume_order_materials();

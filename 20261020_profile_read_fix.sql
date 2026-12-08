begin;
-- Preserve existing row-level policies and grant no access to anonymous users.
grant select(id,full_name,phone,role,status,app_data) on public.profiles to authenticated;
notify pgrst, 'reload schema';
commit;

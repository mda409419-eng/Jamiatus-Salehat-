-- Align the server-side Admin identity helper with the actual admins table.
-- The prior helper referenced a non-existent admin_users table, causing Admin
-- RLS checks and moderation RPC authorization to fail.

begin;

create or replace function public.is_jamiatus_admin()
returns boolean
language sql
stable
security definer
set search_path = public
as $function$
  select auth.uid() is not null
     and exists (
       select 1
       from public.admins a
       where a.user_id = auth.uid()
     );
$function$;

revoke all on function public.is_jamiatus_admin() from public;
grant execute on function public.is_jamiatus_admin() to authenticated;

commit;

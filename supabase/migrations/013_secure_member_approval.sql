-- Prevent members from self-approving by restricting direct profile updates.
-- Admin approval/rejection is routed through a server-side Admin-checked RPC.
-- Existing profile rows and membership statuses are not modified by this migration.
begin;

revoke update on table public.profiles from authenticated;
grant update (full_name, username, bio, avatar_url)
  on table public.profiles to authenticated;

create or replace function public.admin_set_member_approval(
  p_user_id uuid,
  p_status text
)
returns void
language plpgsql
security definer
set search_path = public
as $function$
begin
  if auth.uid() is null or not public.is_jamiatus_admin() then
    raise exception 'Administrator authorization required'
      using errcode = '42501';
  end if;

  if p_user_id is null or p_status not in ('approved', 'rejected') then
    raise exception 'Invalid member approval request';
  end if;

  update public.profiles
     set approval_status = p_status
   where id = p_user_id;

  if not found then
    raise exception 'Member not found';
  end if;
end;
$function$;

revoke all on function public.admin_set_member_approval(uuid, text) from public;
grant execute on function public.admin_set_member_approval(uuid, text) to authenticated;

commit;

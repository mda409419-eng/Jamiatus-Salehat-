-- Jamiatus Salehat: prevent destructive Admin content deletion
-- Additive only. Existing rows and media are preserved.
-- Admin moderation must use admin_set_content_visibility() to hide/restore.

begin;

-- Keep SECURITY DEFINER helpers from exposing other members' block/ban state via RPC.
-- Block checks run as the caller, so user_blocks RLS limits visible rows to blocks involving auth.uid().
create or replace function public.is_blocked_between(p_user_a uuid, p_user_b uuid)
returns boolean
language sql
stable
security invoker
set search_path = public
as $function$
  select p_user_a is not null
     and p_user_b is not null
     and exists (
       select 1
       from public.user_blocks b
       where (b.blocker_id = p_user_a and b.blocked_id = p_user_b)
          or (b.blocker_id = p_user_b and b.blocked_id = p_user_a)
     );
$function$;

revoke all on function public.is_blocked_between(uuid, uuid) from public;
grant execute on function public.is_blocked_between(uuid, uuid) to authenticated;

-- Ban status can only be queried for the current authenticated account.
create or replace function public.is_jamiatus_banned(check_user_id uuid default auth.uid())
returns boolean
language sql
stable
security definer
set search_path = public
as $function$
  select check_user_id is not null
     and check_user_id = auth.uid()
     and exists (
       select 1
       from public.admin_bans b
       where b.user_id = check_user_id
         and b.revoked_at is null
         and (b.expires_at is null or b.expires_at > now())
     );
$function$;

revoke all on function public.is_jamiatus_banned(uuid) from public;
grant execute on function public.is_jamiatus_banned(uuid) to authenticated;

create or replace function public.prevent_admin_content_delete()
returns trigger
language plpgsql
security definer
set search_path = public
as $function$
begin
  if auth.uid() is not null and public.is_jamiatus_admin() then
    raise exception 'Administrators must hide or restore content; direct deletion is disabled'
      using errcode = '42501';
  end if;
  return old;
end;
$function$;

revoke all on function public.prevent_admin_content_delete() from public;

drop trigger if exists prevent_admin_delete_posts on public.posts;
create trigger prevent_admin_delete_posts
before delete on public.posts
for each row execute function public.prevent_admin_content_delete();

drop trigger if exists prevent_admin_delete_stories on public.stories;
create trigger prevent_admin_delete_stories
before delete on public.stories
for each row execute function public.prevent_admin_content_delete();

drop trigger if exists prevent_admin_delete_comments on public.post_comments;
create trigger prevent_admin_delete_comments
before delete on public.post_comments
for each row execute function public.prevent_admin_content_delete();



-- Restrict policy helpers to the roles that actually use them.
-- is_jamiatus_admin() and is_jamiatus_approved() are only used by authenticated
-- member/Admin policies. Do not expose these SECURITY DEFINER helpers to anon.
revoke all on function public.is_jamiatus_admin() from public;
grant execute on function public.is_jamiatus_admin() to authenticated;

revoke all on function public.is_jamiatus_approved() from public;
grant execute on function public.is_jamiatus_approved() to authenticated;

-- Trigger functions are invoked by their attached triggers, not by client RPC.
-- Remove direct EXECUTE access while preserving the triggers themselves.
revoke all on function public.audit_admin_ban_change() from public;
revoke all on function public.audit_admin_content_delete() from public;
revoke all on function public.audit_content_report_review() from public;
revoke all on function public.audit_profile_approval_change() from public;
revoke all on function public.prevent_admin_content_delete() from public;

commit;

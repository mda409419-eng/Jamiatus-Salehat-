begin;

alter table public.profiles
  add column if not exists admin_review_pending boolean not null default true;
update public.profiles set admin_review_pending = false;

alter table public.posts
  add column if not exists moderation_review_pending boolean not null default true;
update public.posts set moderation_review_pending = false;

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
    raise exception 'Administrator authorization required' using errcode = '42501';
  end if;
  if p_user_id is null or p_status not in ('approved', 'rejected') then
    raise exception 'Invalid member approval request';
  end if;
  update public.profiles
     set approval_status = p_status,
         admin_review_pending = false
   where id = p_user_id;
  if not found then raise exception 'Member not found'; end if;
end;
$function$;
revoke all on function public.admin_set_member_approval(uuid,text) from public;
grant execute on function public.admin_set_member_approval(uuid,text) to authenticated;

create or replace function public.admin_set_post_review(
  p_post_id uuid,
  p_approved boolean,
  p_reason text default null
)
returns void
language plpgsql
security definer
set search_path = public
as $function$
begin
  if auth.uid() is null or not public.is_jamiatus_admin() then
    raise exception 'Administrator authorization required' using errcode = '42501';
  end if;
  if p_post_id is null then raise exception 'Post ID is required'; end if;
  if not p_approved and (p_reason is null or char_length(btrim(p_reason)) < 3) then
    raise exception 'A moderation reason of at least 3 characters is required';
  end if;
  update public.posts
     set moderation_review_pending = false,
         moderation_hidden_at = case when p_approved then moderation_hidden_at else now() end,
         moderation_hidden_by = case when p_approved then moderation_hidden_by else auth.uid() end,
         moderation_reason = case when p_approved then moderation_reason else btrim(p_reason) end
   where id = p_post_id;
  if not found then raise exception 'Post or Reel not found'; end if;
  insert into public.admin_audit_logs(admin_id,action,target_type,target_id,reason,details)
  values(auth.uid(),case when p_approved then 'content_review_approved' else 'content_review_rejected' end,
         case when exists(select 1 from public.posts where id=p_post_id and media_type='video') then 'reel' else 'post' end,
         p_post_id,p_reason,'{}'::jsonb);
end;
$function$;
revoke all on function public.admin_set_post_review(uuid,boolean,text) from public;
grant execute on function public.admin_set_post_review(uuid,boolean,text) to authenticated;

commit;
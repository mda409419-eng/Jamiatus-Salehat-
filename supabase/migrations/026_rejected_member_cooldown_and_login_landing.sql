begin;

alter table public.profiles
  add column if not exists rejected_at timestamptz,
  add column if not exists rejected_until timestamptz;

-- Existing rejected accounts start a fresh 24-hour cooldown from this rollout.
update public.profiles
set rejected_at = now(),
    rejected_until = now() + interval '24 hours'
where approval_status = 'rejected'
  and rejected_until is null;

-- Do not allow ordinary members to change their own moderation/review state.
create or replace function public.protect_profile_review_fields()
returns trigger
language plpgsql
set search_path = public
as $function$
begin
  if current_user in ('authenticated', 'anon')
     and not public.is_jamiatus_admin() then
    if new.approval_status is distinct from old.approval_status
       or new.admin_review_pending is distinct from old.admin_review_pending
       or new.rejected_at is distinct from old.rejected_at
       or new.rejected_until is distinct from old.rejected_until then
      raise exception 'Only an administrator can change account review status'
        using errcode = '42501';
    end if;
  end if;
  return new;
end;
$function$;

drop trigger if exists protect_profile_review_fields on public.profiles;
create trigger protect_profile_review_fields
before update on public.profiles
for each row execute function public.protect_profile_review_fields();

-- Preserve the existing admin-only authorization, adding a 24-hour rejection timer.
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
         admin_review_pending = false,
         rejected_at = case when p_status = 'rejected' then now() else null end,
         rejected_until = case when p_status = 'rejected' then now() + interval '24 hours' else null end
   where id = p_user_id;

  if not found then raise exception 'Member not found'; end if;
end;
$function$;

-- After the cooldown, the rejected identity can re-apply only after a fresh email/SMS OTP.
create or replace function public.reapply_after_rejection(p_full_name text)
returns void
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_id uuid := auth.uid();
  v_status text;
  v_until timestamptz;
begin
  if v_id is null then
    raise exception 'Sign in is required' using errcode = '42501';
  end if;
  -- Require the latest authentication method in the signed JWT to be a fresh OTP,
  -- not merely a password session that could call this RPC directly.
  if coalesce(auth.jwt()->'amr'->0->>'method', '') <> 'otp' then
    raise exception 'A fresh email or SMS OTP verification is required' using errcode = '42501';
  end if;
  if p_full_name is null or char_length(btrim(p_full_name)) < 2 or char_length(btrim(p_full_name)) > 80 then
    raise exception 'Enter a name between 2 and 80 characters';
  end if;

  select approval_status, rejected_until
    into v_status, v_until
    from public.profiles
   where id = v_id
   for update;

  if not found or v_status <> 'rejected' then
    raise exception 'No rejected application is available';
  end if;
  if v_until is null or v_until > now() then
    raise exception 'The 24-hour rejection period has not ended';
  end if;

  update public.profiles
     set full_name = btrim(p_full_name),
         approval_status = 'approved',
         admin_review_pending = true,
         rejected_at = null,
         rejected_until = null
   where id = v_id;
end;
$function$;

revoke all on function public.reapply_after_rejection(text) from public, anon;
grant execute on function public.reapply_after_rejection(text) to authenticated;

-- Remove the permissive SELECT policy that exposed every profile, including rejected accounts.
drop policy if exists "profiles readable" on public.profiles;

-- Replace overlapping read policies with a single rule that checks both the viewer
-- and the content owner's current approved status. Admins retain moderation access.
drop policy if exists "Approved members can read posts" on public.posts;
drop policy if exists "posts readable" on public.posts;
create policy "posts readable"
on public.posts for select
using (
  public.is_jamiatus_admin()
  or (
    public.is_jamiatus_approved()
    and moderation_hidden_at is null
    and not public.is_jamiatus_banned((select auth.uid()))
    and not public.is_blocked_between((select auth.uid()), user_id)
    and exists (
      select 1 from public.profiles author
      where author.id = posts.user_id
        and author.approval_status = 'approved'
    )
  )
);

drop policy if exists "Approved members can read stories" on public.stories;
drop policy if exists "stories readable" on public.stories;
create policy "stories readable"
on public.stories for select
using (
  public.is_jamiatus_admin()
  or (
    public.is_jamiatus_approved()
    and expires_at > now()
    and moderation_hidden_at is null
    and not public.is_jamiatus_banned((select auth.uid()))
    and not public.is_blocked_between((select auth.uid()), user_id)
    and exists (
      select 1 from public.profiles author
      where author.id = stories.user_id
        and author.approval_status = 'approved'
    )
  )
);

drop policy if exists "Approved members can read comments" on public.post_comments;
drop policy if exists "Members can read post comments" on public.post_comments;
create policy "Approved members read visible comments"
on public.post_comments for select
using (
  public.is_jamiatus_admin()
  or (
    public.is_jamiatus_approved()
    and moderation_hidden_at is null
    and not public.is_jamiatus_banned((select auth.uid()))
    and not public.is_blocked_between((select auth.uid()), user_id)
    and exists (
      select 1 from public.profiles author
      where author.id = post_comments.user_id
        and author.approval_status = 'approved'
    )
  )
);

drop policy if exists "Approved members can read post likes" on public.post_likes;
drop policy if exists "Members can read post likes" on public.post_likes;
create policy "Approved members read post likes"
on public.post_likes for select
using (
  public.is_jamiatus_admin()
  or (
    public.is_jamiatus_approved()
    and exists (
      select 1 from public.posts p
      where p.id = post_likes.post_id
    )
  )
);

drop policy if exists "Approved members can read story likes" on public.story_likes;
drop policy if exists "Authenticated users can read story likes" on public.story_likes;
create policy "Approved members read story likes"
on public.story_likes for select
using (public.is_jamiatus_admin() or public.is_jamiatus_approved());

drop policy if exists "Approved members can read story replies" on public.story_replies;
drop policy if exists "Authenticated users can read story replies" on public.story_replies;
create policy "Approved members read story replies"
on public.story_replies for select
using (public.is_jamiatus_admin() or public.is_jamiatus_approved());

-- A rejected account cannot continue reading private chats after rejection.
drop policy if exists "messages participants read" on public.messages;
create policy "messages participants read"
on public.messages for select
using (
  public.is_jamiatus_admin()
  or (
    public.is_jamiatus_approved()
    and (
      (select auth.uid()) = sender_id
      or (select auth.uid()) = receiver_id
    )
    and not public.is_jamiatus_banned((select auth.uid()))
    and not public.is_blocked_between(
      (select auth.uid()),
      case when sender_id = (select auth.uid()) then receiver_id else sender_id end
    )
  )
);

commit;
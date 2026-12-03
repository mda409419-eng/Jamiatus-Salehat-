-- Jamiatus Salehat: non-destructive content moderation
-- Hide/restore content without deleting existing posts, stories or comments.
begin;

alter table public.posts
  add column if not exists moderation_hidden_at timestamptz,
  add column if not exists moderation_hidden_by uuid references public.profiles(id) on delete restrict,
  add column if not exists moderation_reason text;

alter table public.stories
  add column if not exists moderation_hidden_at timestamptz,
  add column if not exists moderation_hidden_by uuid references public.profiles(id) on delete restrict,
  add column if not exists moderation_reason text;

alter table public.post_comments
  add column if not exists moderation_hidden_at timestamptz,
  add column if not exists moderation_hidden_by uuid references public.profiles(id) on delete restrict,
  add column if not exists moderation_reason text;

drop policy if exists "Hide moderated posts from members" on public.posts;
create policy "Hide moderated posts from members"
  on public.posts as restrictive for select to authenticated
  using (public.is_jamiatus_admin() or moderation_hidden_at is null);

drop policy if exists "Hide moderated stories from members" on public.stories;
create policy "Hide moderated stories from members"
  on public.stories as restrictive for select to authenticated
  using (public.is_jamiatus_admin() or moderation_hidden_at is null);

drop policy if exists "Hide moderated comments from members" on public.post_comments;
create policy "Hide moderated comments from members"
  on public.post_comments as restrictive for select to authenticated
  using (public.is_jamiatus_admin() or moderation_hidden_at is null);

create or replace function public.admin_set_content_visibility(
  p_table text,
  p_id uuid,
  p_hidden boolean,
  p_reason text default null
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_owner uuid;
  v_action text;
begin
  if auth.uid() is null or not public.is_jamiatus_admin() then
    raise exception 'Administrator authorization required' using errcode = '42501';
  end if;
  if p_table not in ('posts','stories','post_comments') then
    raise exception 'Unsupported content type';
  end if;
  if p_hidden and (p_reason is null or char_length(btrim(p_reason)) < 3) then
    raise exception 'A moderation reason of at least 3 characters is required';
  end if;

  if p_table = 'posts' then
    update public.posts set moderation_hidden_at = case when p_hidden then now() else null end,
      moderation_hidden_by = case when p_hidden then auth.uid() else null end,
      moderation_reason = case when p_hidden then btrim(p_reason) else null end
      where id = p_id returning user_id into v_owner;
  elsif p_table = 'stories' then
    update public.stories set moderation_hidden_at = case when p_hidden then now() else null end,
      moderation_hidden_by = case when p_hidden then auth.uid() else null end,
      moderation_reason = case when p_hidden then btrim(p_reason) else null end
      where id = p_id returning user_id into v_owner;
  else
    update public.post_comments set moderation_hidden_at = case when p_hidden then now() else null end,
      moderation_hidden_by = case when p_hidden then auth.uid() else null end,
      moderation_reason = case when p_hidden then btrim(p_reason) else null end
      where id = p_id returning user_id into v_owner;
  end if;

  if v_owner is null then raise exception 'Content not found'; end if;
  v_action := case when p_hidden then 'content_hidden' else 'content_restored' end;
  insert into public.admin_audit_logs
    (admin_id, action, target_type, target_id, reason, details)
  values
    (auth.uid(), v_action, p_table, p_id, p_reason,
     jsonb_build_object('owner_id', v_owner));
end;
$$;

revoke all on function public.admin_set_content_visibility(text, uuid, boolean, text) from public;
grant execute on function public.admin_set_content_visibility(text, uuid, boolean, text) to authenticated;


-- Record Admin approval/rejection changes in the same append-only audit log.
create or replace function public.audit_profile_approval_change()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if old.approval_status is distinct from new.approval_status then
    if auth.uid() is null or not public.is_jamiatus_admin() then
      raise exception 'Administrator authorization required' using errcode = '42501';
    end if;
    insert into public.admin_audit_logs
      (admin_id, action, target_type, target_id, reason, details)
    values
      (auth.uid(), 'membership_status_changed', 'user', new.id,
       new.approval_status,
       jsonb_build_object('old_status', old.approval_status,
                          'new_status', new.approval_status));
  end if;
  return new;
end;
$$;

drop trigger if exists audit_profile_approval_change on public.profiles;
create trigger audit_profile_approval_change
after update of approval_status on public.profiles
for each row execute function public.audit_profile_approval_change();

commit;

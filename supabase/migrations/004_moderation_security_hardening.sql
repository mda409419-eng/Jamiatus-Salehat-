-- Jamiatus Salehat moderation hardening (additive; preserve existing content/messages)
-- Apply only after reviewing in Supabase SQL Editor. Never put service-role keys in the browser.

begin;

-- Tie moderation records to real profiles without cascading deletion of user content.
do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'content_reports_reported_user_fk') then
    alter table public.content_reports
      add constraint content_reports_reported_user_fk
      foreign key (reported_user_id) references public.profiles(id) on delete restrict;
  end if;
  if not exists (select 1 from pg_constraint where conname = 'admin_bans_user_fk') then
    alter table public.admin_bans
      add constraint admin_bans_user_fk
      foreign key (user_id) references public.profiles(id) on delete restrict;
  end if;
  if not exists (select 1 from pg_constraint where conname = 'admin_bans_created_by_fk') then
    alter table public.admin_bans
      add constraint admin_bans_created_by_fk
      foreign key (created_by) references public.profiles(id) on delete restrict;
  end if;
end $$;

-- Block checks are evaluated server-side by RLS, not by client-side buttons.
create or replace function public.is_blocked_between(p_user_a uuid, p_user_b uuid)
returns boolean
language sql stable security definer
set search_path = public
as $$
  select p_user_a is not null and p_user_b is not null and exists (
    select 1 from public.user_blocks b
    where (b.blocker_id = p_user_a and b.blocked_id = p_user_b)
       or (b.blocker_id = p_user_b and b.blocked_id = p_user_a)
  );
$$;
revoke all on function public.is_blocked_between(uuid, uuid) from public;
grant execute on function public.is_blocked_between(uuid, uuid) to authenticated;

-- Only the RPC below may create reports. It validates the target and builds the snapshot itself.
drop policy if exists "Users can submit reports as themselves" on public.content_reports;
revoke insert on public.content_reports from authenticated;

create or replace function public.submit_content_report(
  p_target_type text,
  p_target_id uuid,
  p_reason text,
  p_details text default null
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_reported_user uuid;
  v_snapshot jsonb;
  v_id uuid;
begin
  if auth.uid() is null then
    raise exception 'Sign in required' using errcode = '42501';
  end if;
  if p_reason is null or char_length(btrim(p_reason)) not between 3 and 80 then
    raise exception 'Reason must be 3 to 80 characters';
  end if;
  if p_details is not null and char_length(p_details) > 1500 then
    raise exception 'Details are too long';
  end if;

  if p_target_type = 'user' then
    select to_jsonb(p), p.id into v_snapshot, v_reported_user
    from public.profiles p where p.id = p_target_id;
  elsif p_target_type in ('post','reel') then
    select to_jsonb(p), p.user_id into v_snapshot, v_reported_user
    from public.posts p
    where p.id = p_target_id
      and (p_target_type <> 'reel' or lower(coalesce(p.media_type,'')) in ('video','reel'));
  elsif p_target_type = 'story' then
    select to_jsonb(s), s.user_id into v_snapshot, v_reported_user
    from public.stories s where s.id = p_target_id;
  elsif p_target_type = 'comment' then
    select to_jsonb(c), c.user_id into v_snapshot, v_reported_user
    from public.post_comments c where c.id = p_target_id;
  elsif p_target_type = 'message' then
    select to_jsonb(m), case when m.sender_id = auth.uid() then m.receiver_id else m.sender_id end
      into v_snapshot, v_reported_user
    from public.messages m
    where m.id = p_target_id and (m.sender_id = auth.uid() or m.receiver_id = auth.uid());
  else
    raise exception 'Unsupported report target';
  end if;

  if v_snapshot is null or v_reported_user is null then
    raise exception 'Report target not found or not accessible';
  end if;
  if v_reported_user = auth.uid() then
    raise exception 'You cannot report yourself';
  end if;

  insert into public.content_reports
    (reporter_id, target_type, target_id, reported_user_id, reason, details, target_snapshot)
  values
    (auth.uid(), p_target_type, p_target_id, v_reported_user, btrim(p_reason),
     nullif(btrim(p_details),''), v_snapshot)
  returning id into v_id;
  return v_id;
end;
$$;
revoke all on function public.submit_content_report(text, uuid, text, text) from public;
grant execute on function public.submit_content_report(text, uuid, text, text) to authenticated;

-- Users can read their own reports; Admin retains moderation visibility.
-- Prevent reporters from changing report ownership, target, reason, or evidence.
revoke update on public.content_reports from authenticated;
drop policy if exists "Admins can review reports" on public.content_reports;
create policy "Admins can review reports"
  on public.content_reports for update to authenticated
  using (public.is_jamiatus_admin())
  with check (public.is_jamiatus_admin());
grant update (status, admin_notes, reviewed_by, reviewed_at, updated_at)
  on public.content_reports to authenticated;

-- Guard social interactions in RLS. Admin moderation remains possible.
drop policy if exists "Block and ban guard posts" on public.posts;
create policy "Block and ban guard posts"
  on public.posts as restrictive for all to authenticated
  using (
    public.is_jamiatus_admin()
    or (not public.is_jamiatus_banned(auth.uid())
        and not public.is_blocked_between(auth.uid(), user_id))
  )
  with check (
    public.is_jamiatus_admin()
    or (not public.is_jamiatus_banned(auth.uid())
        and not public.is_blocked_between(auth.uid(), user_id))
  );

drop policy if exists "Block and ban guard stories" on public.stories;
create policy "Block and ban guard stories"
  on public.stories as restrictive for all to authenticated
  using (
    public.is_jamiatus_admin()
    or (not public.is_jamiatus_banned(auth.uid())
        and not public.is_blocked_between(auth.uid(), user_id))
  )
  with check (
    public.is_jamiatus_admin()
    or (not public.is_jamiatus_banned(auth.uid())
        and not public.is_blocked_between(auth.uid(), user_id))
  );

drop policy if exists "Block and ban guard messages" on public.messages;
create policy "Block and ban guard messages"
  on public.messages as restrictive for all to authenticated
  using (
    public.is_jamiatus_admin()
    or (not public.is_jamiatus_banned(auth.uid())
        and not public.is_blocked_between(
          auth.uid(),
          case when sender_id = auth.uid() then receiver_id else sender_id end
        ))
  )
  with check (
    public.is_jamiatus_admin()
    or (sender_id = auth.uid()
        and not public.is_jamiatus_banned(auth.uid())
        and not public.is_blocked_between(auth.uid(), receiver_id))
  );

drop policy if exists "Block and ban guard follows" on public.follows;
create policy "Block and ban guard follows"
  on public.follows as restrictive for all to authenticated
  using (
    public.is_jamiatus_admin()
    or (not public.is_jamiatus_banned(auth.uid())
        and not public.is_blocked_between(follower_id, following_id))
  )
  with check (
    public.is_jamiatus_admin()
    or (follower_id = auth.uid()
        and not public.is_jamiatus_banned(auth.uid())
        and not public.is_blocked_between(follower_id, following_id))
  );

drop policy if exists "Block and ban guard comments" on public.post_comments;
create policy "Block and ban guard comments"
  on public.post_comments as restrictive for all to authenticated
  using (
    public.is_jamiatus_admin()
    or (not public.is_jamiatus_banned(auth.uid())
        and not public.is_blocked_between(auth.uid(), user_id))
  )
  with check (
    public.is_jamiatus_admin()
    or (user_id = auth.uid()
        and not public.is_jamiatus_banned(auth.uid())
        and not public.is_blocked_between(auth.uid(), user_id))
  );

-- Audit every ban/revocation automatically, so moderation actions cannot silently bypass the log.
create or replace function public.audit_admin_ban_change()
returns trigger
language plpgsql security definer
set search_path = public
as $$
begin
  if auth.uid() is null or not public.is_jamiatus_admin() then
    raise exception 'Administrator authorization required' using errcode = '42501';
  end if;
  insert into public.admin_audit_logs
    (admin_id, action, target_type, target_id, reason, details)
  values (
    auth.uid(),
    case when TG_OP = 'INSERT' then 'user_banned' else 'ban_updated_or_revoked' end,
    'user',
    coalesce(new.user_id, old.user_id),
    coalesce(new.reason, old.reason),
    jsonb_build_object('ban_id', coalesce(new.id, old.id),
                       'expires_at', coalesce(new.expires_at, old.expires_at),
                       'revoked_at', new.revoked_at)
  );
  return new;
end;
$$;
drop trigger if exists audit_admin_ban_change on public.admin_bans;
create trigger audit_admin_ban_change
after insert or update on public.admin_bans
for each row execute function public.audit_admin_ban_change();

-- Audit log is append-only for authenticated clients.
revoke insert, update, delete, truncate on public.admin_audit_logs from anon, authenticated;

commit;

-- Jamiatus Salehat: secure moderation foundation
-- Additive migration only. Does not delete or rewrite existing users, posts, stories or messages.
-- Apply through Supabase SQL Editor after reviewing this file.

begin;

create table if not exists public.user_blocks (
  blocker_id uuid not null references public.profiles(id) on delete cascade,
  blocked_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  constraint user_blocks_no_self_block check (blocker_id <> blocked_id),
  constraint user_blocks_pkey primary key (blocker_id, blocked_id)
);

create index if not exists user_blocks_blocked_id_idx
  on public.user_blocks (blocked_id, created_at desc);

alter table public.user_blocks enable row level security;

drop policy if exists "Users can see blocks involving them" on public.user_blocks;
create policy "Users can see blocks involving them"
  on public.user_blocks for select to authenticated
  using (blocker_id = auth.uid() or blocked_id = auth.uid());

drop policy if exists "Users can block others as themselves" on public.user_blocks;
create policy "Users can block others as themselves"
  on public.user_blocks for insert to authenticated
  with check (blocker_id = auth.uid() and blocker_id <> blocked_id);

drop policy if exists "Users can unblock users they blocked" on public.user_blocks;
create policy "Users can unblock users they blocked"
  on public.user_blocks for delete to authenticated
  using (blocker_id = auth.uid());

grant select, insert, delete on public.user_blocks to authenticated;

create table if not exists public.content_reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references public.profiles(id) on delete restrict,
  target_type text not null check (target_type in ('user', 'message', 'post', 'reel', 'story', 'comment')),
  target_id uuid,
  reported_user_id uuid,
  reason text not null check (char_length(btrim(reason)) between 3 and 80),
  details text check (details is null or char_length(details) <= 1500),
  target_snapshot jsonb not null default '{}'::jsonb,
  status text not null default 'pending'
    check (status in ('pending', 'reviewing', 'resolved', 'dismissed')),
  admin_notes text check (admin_notes is null or char_length(admin_notes) <= 2000),
  reviewed_by uuid,
  reviewed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint content_reports_target_check check (
    (target_type = 'user' and reported_user_id is not null)
    or
    (target_type <> 'user' and target_id is not null)
  )
);

create index if not exists content_reports_status_created_idx
  on public.content_reports (status, created_at desc);
create index if not exists content_reports_reporter_created_idx
  on public.content_reports (reporter_id, created_at desc);
create index if not exists content_reports_target_idx
  on public.content_reports (target_type, target_id);
create index if not exists content_reports_reported_user_idx
  on public.content_reports (reported_user_id);

alter table public.content_reports enable row level security;

drop policy if exists "Users can submit reports as themselves" on public.content_reports;
create policy "Users can submit reports as themselves"
  on public.content_reports for insert to authenticated
  with check (
    reporter_id = auth.uid()
    and (reported_user_id is null or reported_user_id <> auth.uid())
  );

drop policy if exists "Reporters and admins can read reports" on public.content_reports;
create policy "Reporters and admins can read reports"
  on public.content_reports for select to authenticated
  using (reporter_id = auth.uid() or public.is_jamiatus_admin());

drop policy if exists "Admins can review reports" on public.content_reports;
create policy "Admins can review reports"
  on public.content_reports for update to authenticated
  using (public.is_jamiatus_admin())
  with check (public.is_jamiatus_admin());

grant select, insert, update on public.content_reports to authenticated;

create table if not exists public.admin_bans (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null,
  reason text not null check (char_length(btrim(reason)) between 3 and 1000),
  expires_at timestamptz,
  created_by uuid not null,
  created_at timestamptz not null default now(),
  revoked_by uuid,
  revoked_at timestamptz,
  check (expires_at is null or expires_at > created_at)
);

create index if not exists admin_bans_user_active_idx
  on public.admin_bans (user_id, expires_at desc)
  where revoked_at is null;

alter table public.admin_bans enable row level security;

drop policy if exists "Admins can read bans" on public.admin_bans;
create policy "Admins can read bans"
  on public.admin_bans for select to authenticated
  using (public.is_jamiatus_admin());

drop policy if exists "Admins can create bans" on public.admin_bans;
create policy "Admins can create bans"
  on public.admin_bans for insert to authenticated
  with check (public.is_jamiatus_admin() and created_by = auth.uid());

drop policy if exists "Admins can revoke bans" on public.admin_bans;
create policy "Admins can revoke bans"
  on public.admin_bans for update to authenticated
  using (public.is_jamiatus_admin())
  with check (public.is_jamiatus_admin());

grant select, insert, update on public.admin_bans to authenticated;

create table if not exists public.admin_audit_logs (
  id bigint generated always as identity primary key,
  admin_id uuid not null,
  action text not null check (char_length(btrim(action)) between 2 and 100),
  target_type text,
  target_id uuid,
  reason text,
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create index if not exists admin_audit_logs_created_idx
  on public.admin_audit_logs (created_at desc);
create index if not exists admin_audit_logs_admin_idx
  on public.admin_audit_logs (admin_id, created_at desc);

alter table public.admin_audit_logs enable row level security;

drop policy if exists "Admins can read audit logs" on public.admin_audit_logs;
create policy "Admins can read audit logs"
  on public.admin_audit_logs for select to authenticated
  using (public.is_jamiatus_admin());

grant select on public.admin_audit_logs to authenticated;

create or replace function public.is_jamiatus_banned(check_user_id uuid default auth.uid())
returns boolean
language sql
stable
security definer
set search_path = public
as $function$
  select exists (
    select 1
    from public.admin_bans b
    where b.user_id = check_user_id
      and b.revoked_at is null
      and (b.expires_at is null or b.expires_at > now())
  );
$function$;

revoke all on function public.is_jamiatus_banned(uuid) from public;
grant execute on function public.is_jamiatus_banned(uuid) to authenticated;

create or replace function public.admin_write_audit_log(
  p_action text,
  p_target_type text default null,
  p_target_id uuid default null,
  p_reason text default null,
  p_details jsonb default '{}'::jsonb
)
returns bigint
language plpgsql
security definer
set search_path = public
as $function$
declare
  new_log_id bigint;
begin
  if auth.uid() is null or not public.is_jamiatus_admin() then
    raise exception 'Administrator authorization required' using errcode = '42501';
  end if;

  if p_action is null or char_length(btrim(p_action)) not between 2 and 100 then
    raise exception 'Invalid audit action';
  end if;

  insert into public.admin_audit_logs
    (admin_id, action, target_type, target_id, reason, details)
  values
    (auth.uid(), btrim(p_action), p_target_type, p_target_id, p_reason,
     coalesce(p_details, '{}'::jsonb))
  returning id into new_log_id;

  return new_log_id;
end;
$function$;

revoke all on function public.admin_write_audit_log(text, text, uuid, text, jsonb) from public;
grant execute on function public.admin_write_audit_log(text, text, uuid, text, jsonb) to authenticated;

commit;

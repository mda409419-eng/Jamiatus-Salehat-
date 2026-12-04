begin;

-- PostgREST requires table-level INSERT privilege. RLS still restricts each
-- member to inserting only their own profile row.
grant insert on table public.profiles to authenticated;

-- The client may create the profile, but it cannot self-approve or clear the
-- admin review marker. Force both values at the database boundary.
create or replace function public.enforce_new_profile_review_defaults()
returns trigger
language plpgsql
set search_path = public
as $function$
begin
  if auth.uid() is not null then
    if new.id is distinct from auth.uid() then
      raise exception 'Members may only create their own profile'
        using errcode = '42501';
    end if;
    new.approval_status := 'approved';
    new.admin_review_pending := true;
  end if;
  return new;
end;
$function$;

revoke all on function public.enforce_new_profile_review_defaults() from public, anon, authenticated;

drop trigger if exists enforce_new_profile_review_defaults on public.profiles;
create trigger enforce_new_profile_review_defaults
before insert on public.profiles
for each row execute function public.enforce_new_profile_review_defaults();

-- Repair any Auth account created before profile insertion was fixed.
insert into public.profiles (id, full_name, username, approval_status, admin_review_pending)
select
  u.id,
  coalesce(nullif(btrim(u.raw_user_meta_data->>'full_name'), ''), 'Member'),
  'member_' || substr(replace(u.id::text, '-', ''), 1, 12),
  'approved',
  true
from auth.users u
where not exists (select 1 from public.profiles p where p.id = u.id)
on conflict (id) do nothing;

commit;
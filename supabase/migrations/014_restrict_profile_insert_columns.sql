-- Prevent self-approval during profile creation as well as later profile updates.
-- New profiles continue to receive the database default approval_status='pending'.
-- Existing profile rows are untouched.
begin;

revoke insert on table public.profiles from authenticated;
grant insert (id, full_name, username, bio, avatar_url)
  on table public.profiles to authenticated;

commit;

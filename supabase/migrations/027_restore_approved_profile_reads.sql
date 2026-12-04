begin;

-- The existing profile visibility rule is RESTRICTIVE and only filters rows.
-- PostgreSQL also needs a PERMISSIVE SELECT policy to grant the operation.
-- This permissive grant is intentionally broad; the restrictive policy
-- "Approved members can read profiles" remains the mandatory visibility filter:
-- own profile, approved profiles, or any profile for an administrator.
create policy "Approved member profile read grant"
on public.profiles
as permissive
for select
to authenticated
using (true);

commit;

-- Restrict member-directory and private community-media reads to approved members.
-- Pending users retain access to their own profile and their own uploaded files.
-- Administrators retain access for moderation and registration review.
-- This migration changes access rules only; it does not modify or delete application data.

begin;

create policy "Approved members can read profiles"
on public.profiles
as restrictive
for select
to authenticated
using (
  id = (select auth.uid())
  or approval_status = 'approved'
  or public.is_jamiatus_admin()
);

create policy "Approved members can read community media"
on storage.objects
as restrictive
for select
to authenticated
using (
  bucket_id <> 'community-media'
  or public.is_jamiatus_admin()
  or public.is_jamiatus_approved()
  or (storage.foldername(name))[1] = (select auth.uid())::text
);

commit;

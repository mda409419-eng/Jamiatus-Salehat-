-- Require approved membership for private community content reads.
-- Set a bounded upload size for the private community-media bucket.
-- No application data is modified or deleted.

begin;

create policy "Approved members can read posts"
on public.posts as restrictive
for select to authenticated
using (public.is_jamiatus_approved());

create policy "Approved members can read stories"
on public.stories as restrictive
for select to authenticated
using (public.is_jamiatus_approved());

create policy "Approved members can read comments"
on public.post_comments as restrictive
for select to authenticated
using (public.is_jamiatus_approved());

create policy "Approved members can read post likes"
on public.post_likes as restrictive
for select to authenticated
using (public.is_jamiatus_approved());

create policy "Approved members can read story likes"
on public.story_likes as restrictive
for select to authenticated
using (public.is_jamiatus_approved());

create policy "Approved members can read story replies"
on public.story_replies as restrictive
for select to authenticated
using (public.is_jamiatus_approved());

update storage.buckets
set file_size_limit = 104857600
where id = 'community-media';

commit;
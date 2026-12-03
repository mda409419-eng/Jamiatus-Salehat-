-- Close interaction paths that were not covered by the original block guard.
-- Blocking/unblocking remains reversible; no existing rows are deleted.
begin;
drop policy if exists "Block and ban guard post likes" on public.post_likes;
create policy "Block and ban guard post likes" on public.post_likes as restrictive for insert to authenticated
with check (public.is_jamiatus_admin() or (not public.is_jamiatus_banned(auth.uid()) and exists (
 select 1 from public.posts p where p.id=post_likes.post_id and not public.is_blocked_between(auth.uid(),p.user_id)
)));
drop policy if exists "Block and ban guard message reactions insert" on public.message_reactions;
create policy "Block and ban guard message reactions insert" on public.message_reactions as restrictive for insert to authenticated
with check (public.is_jamiatus_admin() or (user_id=auth.uid() and not public.is_jamiatus_banned(auth.uid()) and exists (
 select 1 from public.messages m where m.id=message_reactions.message_id and
 ((m.sender_id=auth.uid() and not public.is_blocked_between(auth.uid(),m.receiver_id)) or
  (m.receiver_id=auth.uid() and not public.is_blocked_between(auth.uid(),m.sender_id)))
)));
drop policy if exists "Block and ban guard message reactions update" on public.message_reactions;
create policy "Block and ban guard message reactions update" on public.message_reactions as restrictive for update to authenticated
using (public.is_jamiatus_admin() or (user_id=auth.uid() and not public.is_jamiatus_banned(auth.uid()) and exists (
 select 1 from public.messages m where m.id=message_reactions.message_id and
 ((m.sender_id=auth.uid() and not public.is_blocked_between(auth.uid(),m.receiver_id)) or
  (m.receiver_id=auth.uid() and not public.is_blocked_between(auth.uid(),m.sender_id)))
)))
with check (public.is_jamiatus_admin() or (user_id=auth.uid() and not public.is_jamiatus_banned(auth.uid()) and exists (
 select 1 from public.messages m where m.id=message_reactions.message_id and
 ((m.sender_id=auth.uid() and not public.is_blocked_between(auth.uid(),m.receiver_id)) or
  (m.receiver_id=auth.uid() and not public.is_blocked_between(auth.uid(),m.sender_id)))
)));
-- Not used by the current frontend; prevent public inflation of visit totals.
revoke all on function public.record_page_visit() from public, anon, authenticated;
commit;

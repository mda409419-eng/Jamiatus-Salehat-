-- 016: Remove permissive-policy overlaps that bypass owner, block, and ban checks.
-- No rows are deleted or modified by this migration.

drop policy if exists "Block and ban guard posts" on public.posts;
drop policy if exists "Hide moderated posts from members" on public.posts;
drop policy if exists "post owner insert" on public.posts;
create policy "post owner insert" on public.posts for insert to authenticated
with check (auth.uid() = user_id and public.is_jamiatus_approved() and not public.is_jamiatus_banned(auth.uid()));
drop policy if exists "post owner update" on public.posts;
create policy "post owner update" on public.posts for update to authenticated
using (auth.uid() = user_id and not public.is_jamiatus_banned(auth.uid()))
with check (auth.uid() = user_id and not public.is_jamiatus_banned(auth.uid()));

drop policy if exists "Block and ban guard stories" on public.stories;
drop policy if exists "Hide moderated stories from members" on public.stories;
drop policy if exists "story owner insert" on public.stories;
create policy "story owner insert" on public.stories for insert to authenticated
with check (auth.uid() = user_id and public.is_jamiatus_approved() and not public.is_jamiatus_banned(auth.uid()));

drop policy if exists "Block and ban guard comments" on public.post_comments;
drop policy if exists "Hide moderated comments from members" on public.post_comments;
drop policy if exists "comments readable" on public.post_comments;
drop policy if exists "comment as self" on public.post_comments;
drop policy if exists "comment owner delete" on public.post_comments;
drop policy if exists "Approved members can comment" on public.post_comments;
create policy "Approved members can comment" on public.post_comments for insert to authenticated
with check (
  auth.uid() = user_id
  and public.is_jamiatus_approved()
  and not public.is_jamiatus_banned(auth.uid())
  and exists (select 1 from public.posts p where p.id = post_comments.post_id and not public.is_blocked_between(auth.uid(), p.user_id))
);

drop policy if exists "Block and ban guard follows" on public.follows;
drop policy if exists "Members can follow as themselves" on public.follows;
create policy "Members can follow as themselves" on public.follows for insert to authenticated
with check (
  auth.uid() = follower_id and follower_id <> following_id
  and public.is_jamiatus_approved()
  and not public.is_jamiatus_banned(auth.uid())
  and not public.is_blocked_between(follower_id, following_id)
);

drop policy if exists "Block and ban guard messages" on public.messages;
drop policy if exists "message participants delete" on public.messages;
drop policy if exists "Users can unsend own messages" on public.messages;
drop policy if exists "message sender insert" on public.messages;
create policy "message sender insert" on public.messages for insert to authenticated
with check (
  auth.uid() = sender_id
  and public.is_jamiatus_approved()
  and not public.is_jamiatus_banned(auth.uid())
  and not public.is_blocked_between(sender_id, receiver_id)
);

drop policy if exists "Block and ban guard post likes" on public.post_likes;
drop policy if exists "like as self" on public.post_likes;
drop policy if exists "likes readable" on public.post_likes;
drop policy if exists "unlike as self" on public.post_likes;
drop policy if exists "Members can like posts" on public.post_likes;
create policy "Members can like posts" on public.post_likes for insert to authenticated
with check (
  auth.uid() = user_id
  and public.is_jamiatus_approved()
  and not public.is_jamiatus_banned(auth.uid())
  and exists (select 1 from public.posts p where p.id = post_likes.post_id and not public.is_blocked_between(auth.uid(), p.user_id))
);

drop policy if exists "Users can add own chat reactions" on public.message_reactions;
drop policy if exists "Users can change own chat reactions" on public.message_reactions;
drop policy if exists "Block and ban guard message reactions insert" on public.message_reactions;
create policy "Block and ban guard message reactions insert" on public.message_reactions for insert to authenticated
with check (
  user_id = auth.uid()
  and not public.is_jamiatus_banned(auth.uid())
  and exists (
    select 1 from public.messages m where m.id = message_reactions.message_id
    and ((m.sender_id = auth.uid() and not public.is_blocked_between(auth.uid(), m.receiver_id))
      or (m.receiver_id = auth.uid() and not public.is_blocked_between(auth.uid(), m.sender_id)))
  )
);

drop policy if exists "Block and ban guard message reactions update" on public.message_reactions;
create policy "Block and ban guard message reactions update" on public.message_reactions for update to authenticated
using (
  user_id = auth.uid() and not public.is_jamiatus_banned(auth.uid())
  and exists (
    select 1 from public.messages m where m.id = message_reactions.message_id
    and ((m.sender_id = auth.uid() and not public.is_blocked_between(auth.uid(), m.receiver_id))
      or (m.receiver_id = auth.uid() and not public.is_blocked_between(auth.uid(), m.sender_id)))
  )
)
with check (
  user_id = auth.uid() and not public.is_jamiatus_banned(auth.uid())
  and exists (
    select 1 from public.messages m where m.id = message_reactions.message_id
    and ((m.sender_id = auth.uid() and not public.is_blocked_between(auth.uid(), m.receiver_id))
      or (m.receiver_id = auth.uid() and not public.is_blocked_between(auth.uid(), m.sender_id)))
  )
);

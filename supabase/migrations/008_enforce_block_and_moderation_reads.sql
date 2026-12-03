-- Enforce block/ban and moderation visibility in every permissive SELECT policy.
-- PostgreSQL combines permissive policies with OR, so a broad legacy SELECT policy
-- can otherwise bypass a newer restrictive-looking policy.
-- This migration changes policies only; it does not modify or delete content rows.

begin;

alter policy "posts readable" on public.posts
using (
  is_jamiatus_admin()
  or (
    moderation_hidden_at is null
    and not public.is_jamiatus_banned(auth.uid())
    and not public.is_blocked_between(auth.uid(), user_id)
  )
);

alter policy "stories readable" on public.stories
using (
  is_jamiatus_admin()
  or (
    expires_at > now()
    and moderation_hidden_at is null
    and not public.is_jamiatus_banned(auth.uid())
    and not public.is_blocked_between(auth.uid(), user_id)
  )
);

alter policy "Members can read post comments" on public.post_comments
using (
  is_jamiatus_admin()
  or (
    moderation_hidden_at is null
    and not public.is_jamiatus_banned(auth.uid())
    and not public.is_blocked_between(auth.uid(), user_id)
  )
);

alter policy "comments readable" on public.post_comments
using (
  is_jamiatus_admin()
  or (
    moderation_hidden_at is null
    and not public.is_jamiatus_banned(auth.uid())
    and not public.is_blocked_between(auth.uid(), user_id)
  )
);

alter policy "messages participants read" on public.messages
using (
  is_jamiatus_admin()
  or (
    (auth.uid() = sender_id or auth.uid() = receiver_id)
    and not public.is_jamiatus_banned(auth.uid())
    and not public.is_blocked_between(
      auth.uid(),
      case when sender_id = auth.uid() then receiver_id else sender_id end
    )
  )
);

commit;

-- 017: Add indexes for uncovered foreign-key columns to reduce join/delete/update costs.
-- All indexes are additive; no table rows or existing indexes are removed.
create index if not exists admin_bans_created_by_idx on public.admin_bans(created_by);
create index if not exists message_deliveries_user_id_idx on public.message_deliveries(user_id);
create index if not exists message_hidden_users_user_id_idx on public.message_hidden_users(user_id);
create index if not exists message_reactions_user_id_idx on public.message_reactions(user_id);
create index if not exists message_reads_message_id_idx on public.message_reads(message_id);
create index if not exists messages_receiver_id_idx on public.messages(receiver_id);
create index if not exists post_comments_moderation_hidden_by_idx on public.post_comments(moderation_hidden_by);
create index if not exists post_comments_post_id_idx on public.post_comments(post_id);
create index if not exists post_comments_user_id_idx on public.post_comments(user_id);
create index if not exists post_likes_user_id_idx on public.post_likes(user_id);
create index if not exists posts_moderation_hidden_by_idx on public.posts(moderation_hidden_by);
create index if not exists posts_user_id_idx on public.posts(user_id);
create index if not exists stories_moderation_hidden_by_idx on public.stories(moderation_hidden_by);
create index if not exists stories_user_id_idx on public.stories(user_id);
create index if not exists story_likes_user_id_idx on public.story_likes(user_id);
create index if not exists story_replies_user_id_idx on public.story_replies(user_id);

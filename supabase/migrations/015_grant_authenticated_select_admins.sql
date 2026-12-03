-- Allow signed-in users to query the admins table.
-- The existing RLS policy "admins read self" restricts rows to auth.uid() = user_id.
grant select on table public.admins to authenticated;

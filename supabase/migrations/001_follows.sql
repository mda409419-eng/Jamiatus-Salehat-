-- Jamiatus Salehat: follower / following relationship
-- Safe to run once; does not modify or delete existing community data.
create table if not exists public.follows (
  follower_id uuid not null references public.profiles(id) on delete cascade,
  following_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  constraint follows_pkey primary key (follower_id, following_id),
  constraint follows_no_self_follow check (follower_id <> following_id)
);

create index if not exists follows_following_id_created_at_idx
  on public.follows (following_id, created_at desc);
create index if not exists follows_follower_id_created_at_idx
  on public.follows (follower_id, created_at desc);

alter table public.follows enable row level security;

drop policy if exists "Authenticated members can read follows" on public.follows;
create policy "Authenticated members can read follows"
  on public.follows for select
  to authenticated
  using (true);

drop policy if exists "Members can follow as themselves" on public.follows;
create policy "Members can follow as themselves"
  on public.follows for insert
  to authenticated
  with check (auth.uid() = follower_id and follower_id <> following_id);

drop policy if exists "Members can unfollow themselves" on public.follows;
create policy "Members can unfollow themselves"
  on public.follows for delete
  to authenticated
  using (auth.uid() = follower_id);

grant select, insert, delete on public.follows to authenticated;

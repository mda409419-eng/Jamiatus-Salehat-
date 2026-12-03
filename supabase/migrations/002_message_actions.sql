-- Message actions support: per-user hiding and emoji reactions.
create table if not exists public.message_reactions (
  message_id uuid not null references public.messages(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  emoji text not null check (emoji in ('❤️','😂','😮','😢','👍','🙏')),
  created_at timestamptz not null default now(),
  primary key (message_id,user_id)
);
alter table public.message_reactions enable row level security;
drop policy if exists "Users can read chat reactions" on public.message_reactions;
create policy "Users can read chat reactions" on public.message_reactions
for select to authenticated using (
 exists (select 1 from public.messages m
 where m.id=message_id and (m.sender_id=auth.uid() or m.receiver_id=auth.uid()))
);
drop policy if exists "Users can add own chat reactions" on public.message_reactions;
create policy "Users can add own chat reactions" on public.message_reactions
for insert to authenticated with check (
 user_id=auth.uid() and exists (select 1 from public.messages m
 where m.id=message_id and (m.sender_id=auth.uid() or m.receiver_id=auth.uid()))
);
drop policy if exists "Users can change own chat reactions" on public.message_reactions;
create policy "Users can change own chat reactions" on public.message_reactions
for update to authenticated using (user_id=auth.uid()) with check (user_id=auth.uid());
drop policy if exists "Users can remove own chat reactions" on public.message_reactions;
create policy "Users can remove own chat reactions" on public.message_reactions
for delete to authenticated using (user_id=auth.uid());

create table if not exists public.message_hidden_users (
  message_id uuid not null references public.messages(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  hidden_at timestamptz not null default now(),
  primary key (message_id,user_id)
);
alter table public.message_hidden_users enable row level security;
drop policy if exists "Users can read own hidden messages" on public.message_hidden_users;
create policy "Users can read own hidden messages" on public.message_hidden_users
for select to authenticated using (user_id=auth.uid());
drop policy if exists "Users can hide messages for themselves" on public.message_hidden_users;
create policy "Users can hide messages for themselves" on public.message_hidden_users
for insert to authenticated with check (
 user_id=auth.uid() and exists (select 1 from public.messages m
 where m.id=message_id and (m.sender_id=auth.uid() or m.receiver_id=auth.uid()))
);
drop policy if exists "Users can unhide own messages" on public.message_hidden_users;
create policy "Users can unhide own messages" on public.message_hidden_users
for delete to authenticated using (user_id=auth.uid());

-- Allow a sender to unsend only messages they sent.
alter table public.messages enable row level security;
drop policy if exists "Users can unsend own messages" on public.messages;
create policy "Users can unsend own messages" on public.messages
for delete to authenticated using (sender_id=auth.uid());

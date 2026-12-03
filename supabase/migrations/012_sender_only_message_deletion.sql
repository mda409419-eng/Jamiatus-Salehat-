-- Prevent a message recipient from physically deleting a sender's message.
-- "Delete for me" continues to use message_hidden_users; senders may unsend their own.
-- Admin private-message read access is unchanged. No message rows are modified.
begin;

drop policy if exists "Messages sender-only delete guard" on public.messages;

create policy "Messages sender-only delete guard"
  on public.messages
  as restrictive
  for delete
  to authenticated
  using (sender_id = auth.uid());

commit;

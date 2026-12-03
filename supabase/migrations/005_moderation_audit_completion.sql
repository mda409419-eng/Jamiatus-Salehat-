-- Jamiatus Salehat: moderation audit completion
-- Additive only. No existing user/content/message rows are deleted or rewritten.
begin;

-- Log Admin review decisions made on reports.
create or replace function public.audit_content_report_review()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null or not public.is_jamiatus_admin() then
    raise exception 'Administrator authorization required' using errcode = '42501';
  end if;
  if old.status is distinct from new.status
     or old.admin_notes is distinct from new.admin_notes then
    insert into public.admin_audit_logs
      (admin_id, action, target_type, target_id, reason, details)
    values
      (auth.uid(), 'report_reviewed', 'report', new.id,
       new.admin_notes,
       jsonb_build_object('old_status', old.status, 'new_status', new.status,
                          'reporter_id', new.reporter_id,
                          'reported_user_id', new.reported_user_id));
  end if;
  return new;
end;
$$;

drop trigger if exists audit_content_report_review on public.content_reports;
create trigger audit_content_report_review
after update on public.content_reports
for each row execute function public.audit_content_report_review();

-- Log Admin content removals. Existing FK cascade behaviour is unchanged.
create or replace function public.audit_admin_content_delete()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_owner uuid;
  v_id uuid;
begin
  if auth.uid() is null or not public.is_jamiatus_admin() then
    raise exception 'Administrator authorization required' using errcode = '42501';
  end if;
  if tg_table_name = 'posts' then
    v_owner := old.user_id; v_id := old.id;
  elsif tg_table_name = 'stories' then
    v_owner := old.user_id; v_id := old.id;
  elsif tg_table_name = 'post_comments' then
    v_owner := old.user_id; v_id := old.id;
  else
    raise exception 'Unsupported moderation target';
  end if;
  insert into public.admin_audit_logs
    (admin_id, action, target_type, target_id, reason, details)
  values
    (auth.uid(), 'content_deleted', tg_table_name, v_id, null,
     jsonb_build_object('owner_id', v_owner));
  return old;
end;
$$;

drop trigger if exists audit_admin_post_delete on public.posts;
create trigger audit_admin_post_delete
before delete on public.posts
for each row when (public.is_jamiatus_admin())
execute function public.audit_admin_content_delete();

drop trigger if exists audit_admin_story_delete on public.stories;
create trigger audit_admin_story_delete
before delete on public.stories
for each row when (public.is_jamiatus_admin())
execute function public.audit_admin_content_delete();

drop trigger if exists audit_admin_comment_delete on public.post_comments;
create trigger audit_admin_comment_delete
before delete on public.post_comments
for each row when (public.is_jamiatus_admin())
execute function public.audit_admin_content_delete();

commit;

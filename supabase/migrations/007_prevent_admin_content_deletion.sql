-- Jamiatus Salehat: prevent destructive Admin content deletion
-- Additive only. Existing rows and media are preserved.
-- Admin moderation must use admin_set_content_visibility() to hide/restore.

begin;

create or replace function public.prevent_admin_content_delete()
returns trigger
language plpgsql
security definer
set search_path = public
as $function$
begin
  if auth.uid() is not null and public.is_jamiatus_admin() then
    raise exception 'Administrators must hide or restore content; direct deletion is disabled'
      using errcode = '42501';
  end if;
  return old;
end;
$function$;

revoke all on function public.prevent_admin_content_delete() from public;

drop trigger if exists prevent_admin_delete_posts on public.posts;
create trigger prevent_admin_delete_posts
before delete on public.posts
for each row execute function public.prevent_admin_content_delete();

drop trigger if exists prevent_admin_delete_stories on public.stories;
create trigger prevent_admin_delete_stories
before delete on public.stories
for each row execute function public.prevent_admin_content_delete();

drop trigger if exists prevent_admin_delete_comments on public.post_comments;
create trigger prevent_admin_delete_comments
before delete on public.post_comments
for each row execute function public.prevent_admin_content_delete();

commit;

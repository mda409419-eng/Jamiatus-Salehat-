-- Keep the legacy admin helper available to signed-in policy checks only.
-- Anonymous users can read only approved public comments without invoking it.

begin;

drop policy if exists "public read approved comments" on public.public_comments;

create policy "public read approved comments"
on public.public_comments
for select
to anon
using (approved = true);

create policy "authenticated read approved comments"
on public.public_comments
for select
to authenticated
using (approved = true or public.is_jamia_admin());

revoke all on function public.is_jamia_admin() from public;
revoke all on function public.is_jamia_admin() from anon;
grant execute on function public.is_jamia_admin() to authenticated;

commit;

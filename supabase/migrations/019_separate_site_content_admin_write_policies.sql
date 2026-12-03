-- 019: Separate site_content admin writes from public reads.
-- Public/authenticated SELECT remains unchanged; admin write privileges remain unchanged.
drop policy if exists "admin update site content" on public.site_content;
create policy "admin insert site content" on public.site_content
for insert to authenticated
with check (public.is_jamia_admin());
create policy "admin update site content" on public.site_content
for update to authenticated
using (public.is_jamia_admin())
with check (public.is_jamia_admin());
create policy "admin delete site content" on public.site_content
for delete to authenticated
using (public.is_jamia_admin());

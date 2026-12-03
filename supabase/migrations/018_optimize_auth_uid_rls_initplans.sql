-- 018: Evaluate auth.uid() once per statement in existing public-schema RLS policies.
-- Policy names, roles, commands, mode, USING and WITH CHECK expressions are retained.
do $$
declare
  p record;
  v_roles text;
  v_cmd text;
  v_mode text;
  v_using text;
  v_check text;
  v_suffix text;
begin
  for p in
    select pol.polname, pol.polrelid, pol.polcmd, pol.polpermissive, pol.polroles,
           n.nspname, c.relname,
           pg_get_expr(pol.polqual, pol.polrelid) as using_expr,
           pg_get_expr(pol.polwithcheck, pol.polrelid) as check_expr
    from pg_policy pol
    join pg_class c on c.oid = pol.polrelid
    join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public'
  loop
    select string_agg(case when role_oid = 0 then 'PUBLIC' else quote_ident(pg_get_userbyid(role_oid)) end, ', ' order by role_oid)
      into v_roles from unnest(p.polroles) as role_oid;
    v_cmd := case p.polcmd when '*' then 'ALL' when 'r' then 'SELECT' when 'a' then 'INSERT' when 'w' then 'UPDATE' when 'd' then 'DELETE' end;
    v_mode := case when p.polpermissive then 'PERMISSIVE' else 'RESTRICTIVE' end;
    v_using := p.using_expr;
    v_check := p.check_expr;
    if v_using is not null then v_using := regexp_replace(v_using, 'auth[.]uid[(][)]', '(select auth.uid())', 'g'); end if;
    if v_check is not null then v_check := regexp_replace(v_check, 'auth[.]uid[(][)]', '(select auth.uid())', 'g'); end if;
    execute format('drop policy %I on %I.%I', p.polname, p.nspname, p.relname);
    v_suffix := '';
    if v_using is not null then v_suffix := v_suffix || format(' USING (%s)', v_using); end if;
    if v_check is not null then v_suffix := v_suffix || format(' WITH CHECK (%s)', v_check); end if;
    execute format('create policy %I on %I.%I as %s for %s to %s%s', p.polname, p.nspname, p.relname, v_mode, v_cmd, v_roles, v_suffix);
  end loop;
end;
$$;

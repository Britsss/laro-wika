-- Managed Supabase Vault encrypts the stable roster secret at rest. Generate it
-- on the database server, never in source, tool arguments, logs or client config.
do $$ begin
 if not exists(select 1 from vault.secrets where name='lw_roster_password_secret') then
  perform vault.create_secret(encode(extensions.gen_random_bytes(32),'hex'),
   'lw_roster_password_secret','Stable Laro Wika roster credential derivation secret; do not rotate during pending handoffs.');
 end if;
end; $$;

create function public.lw_runtime_roster_secret() returns text
language sql stable security definer set search_path='' as $$
 select decrypted_secret from vault.decrypted_secrets where name='lw_roster_password_secret';
$$;
revoke all on function public.lw_runtime_roster_secret() from public,anon,authenticated;
grant execute on function public.lw_runtime_roster_secret() to service_role;

-- This platform event trigger is not an application RPC. Revoking API execution
-- leaves the automatic RLS event trigger intact.
do $$ begin
 if to_regprocedure('public.rls_auto_enable()') is not null then
  execute 'revoke all on function public.rls_auto_enable() from public,anon,authenticated';
 end if;
end; $$;

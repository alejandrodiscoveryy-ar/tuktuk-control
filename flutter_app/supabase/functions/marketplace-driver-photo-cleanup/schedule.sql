-- Production activation ONLY after migration, Edge deployment, secret setup
-- and authorized smoke test. This is not an automatic migration.
-- Configure TUKTUK_DRIVER_PHOTO_CLEANUP_SECRET in Edge Functions and the
-- identical random value in Vault as tuktuk_driver_photo_cleanup_secret.
-- Deploy the endpoint with gateway JWT verification disabled; it checks
-- the dedicated secret before invoking its service-only RPC.
-- Never print either secret or use it in the client.
begin;
do $$
begin
  if not exists (
    select 1 from vault.decrypted_secrets
    where name = 'tuktuk_driver_photo_cleanup_secret'
      and length(decrypted_secret) >= 32
  ) then
    raise exception 'DRIVER_PHOTO_CLEANUP_SECRET_NOT_CONFIGURED';
  end if;
  if to_regprocedure('public.claim_marketplace_driver_photo_cleanup_service(boolean)') is null then
    raise exception 'DRIVER_PHOTO_CLEANUP_MIGRATION_NOT_APPLIED';
  end if;
end;
$$;

-- Once daily at 08:40 UTC, bounded to 50 files per invocation.
select cron.schedule(
  'tuktuk-driver-photo-cleanup-daily',
  '40 8 * * *',
  $job$
    select net.http_post(
      url := 'https://vvxvnywzgtqhlaqpxyqh.supabase.co/functions/v1/marketplace-driver-photo-cleanup',
      headers := jsonb_build_object(
        'Content-Type', 'application/json',
        'x-tuktuk-photo-cleanup-secret', secret.decrypted_secret
      ),
      body := '{}'::jsonb,
      timeout_milliseconds := 30000
    )
    from vault.decrypted_secrets secret
    where secret.name = 'tuktuk_driver_photo_cleanup_secret'
      and length(secret.decrypted_secret) >= 32
    limit 1;
  $job$
);
commit;

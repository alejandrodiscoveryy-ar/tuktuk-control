-- Supabase Storage owns the physical objects. This migration only manages
-- references, retirement and permission to remove objects through its API.
begin;

create table app_private.marketplace_driver_photo_cleanup (
  asset_id uuid primary key references public.media_assets(id) on delete cascade,
  owner_user_id uuid not null,
  queued_at timestamptz not null default now()
);

create index marketplace_driver_photo_cleanup_owner
  on app_private.marketplace_driver_photo_cleanup(owner_user_id, queued_at);

create index marketplace_media_asset_path
  on public.media_assets(storage_path) where storage_bucket = 'marketplace-media';

alter table app_private.marketplace_driver_photo_cleanup enable row level security;
revoke all on app_private.marketplace_driver_photo_cleanup from public, anon, authenticated;

create function app_private.marketplace_driver_photo_is_referenced(photo_id uuid)
returns boolean language sql stable set search_path = '' as $$
  select exists (
    select 1 from public.media_assets candidate
    join public.media_assets other
      on other.storage_bucket = candidate.storage_bucket
     and other.storage_path = candidate.storage_path and other.id <> candidate.id
    where candidate.id = photo_id and other.storage_bucket = 'marketplace-media'
  ) or exists (
    select 1 from public.driver_profiles
    where photo_asset_id = photo_id or identity_front_asset_id = photo_id
       or identity_back_asset_id = photo_id
  ) or exists (
    select 1 from public.vehicles where main_photo_asset_id = photo_id
  ) or exists (
    select 1 from public.media_assets a
    join public.marketplace_registration_drafts d
      on d.project_id = a.project_id and d.user_id = a.owner_user_id
    where a.id = photo_id
      and photo_id::text in (d.fields->>'driver_photo_id', d.fields->>'vehicle_photo_id',
                            d.fields->>'identity_front_id', d.fields->>'identity_back_id')
  ) or exists (
    select 1 from app_private.marketplace_driver_promo_profiles
    where consent_photo_asset_id = photo_id
  ) or exists (
    select 1 from app_private.marketplace_impulsa_applications
    where submitted_photo_asset_id = photo_id or identity_front_asset_id = photo_id
       or identity_back_asset_id = photo_id
  ) or exists (
    select 1 from app_private.marketplace_driver_identity_reviews
    where identity_front_asset_id = photo_id or identity_back_asset_id = photo_id
  );
$$;

-- Serialize new photo references with retirement. In particular, Impulsa
-- can write a consent/application snapshot while the profile is changing.
create function app_private.guard_marketplace_driver_photo_reference()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  previous_row jsonb;
  next_row jsonb := to_jsonb(new);
  previous_photo text;
  next_photo text;
  photo_status text;
begin
  if tg_op = 'UPDATE' then previous_row := to_jsonb(old); end if;
  if tg_argv[0] = 'fields' then
    previous_photo := previous_row #>> '{fields,driver_photo_id}';
    next_photo := next_row #>> '{fields,driver_photo_id}';
  else
    previous_photo := previous_row ->> tg_argv[0];
    next_photo := next_row ->> tg_argv[0];
  end if;
  if next_photo is null or next_photo is not distinct from previous_photo then
    return new;
  end if;

  select a.status into photo_status
  from public.media_assets a
  join public.projects p on p.id = a.project_id and p.slug = 'tuktuk-control'
  where a.id = next_photo::uuid and a.project_id = new.project_id
    and a.asset_kind = 'driver_photo' and a.storage_bucket = 'marketplace-media'
  for share of a;

  if found and photo_status <> 'available' then
    raise exception 'INVALID_DRIVER_PHOTO' using errcode = '22023';
  end if;
  return new;
end;
$$;

create trigger guard_driver_profile_photo
before insert or update of photo_asset_id on public.driver_profiles
for each row execute function app_private.guard_marketplace_driver_photo_reference('photo_asset_id');

create trigger guard_driver_draft_photo
before insert or update of fields on public.marketplace_registration_drafts
for each row when (new.scope = 'driver')
execute function app_private.guard_marketplace_driver_photo_reference('fields');

create trigger guard_impulsa_consent_photo
before insert or update of consent_photo_asset_id on app_private.marketplace_driver_promo_profiles
for each row execute function app_private.guard_marketplace_driver_photo_reference('consent_photo_asset_id');

create trigger guard_impulsa_application_photo
before insert or update of submitted_photo_asset_id on app_private.marketplace_impulsa_applications
for each row execute function app_private.guard_marketplace_driver_photo_reference('submitted_photo_asset_id');

create function app_private.queue_replaced_marketplace_driver_photo()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if not exists (
    select 1 from public.projects where id = new.project_id and slug = 'tuktuk-control'
  ) then
    return new;
  end if;

  if new.photo_asset_id is not null then
    update public.marketplace_registration_drafts d
    set fields = d.fields - 'driver_photo_id', updated_at = now()
    where d.project_id = new.project_id and d.user_id = new.user_id and d.scope = 'driver'
      and d.fields->>'driver_photo_id' = new.photo_asset_id::text;
  end if;

  if tg_op = 'UPDATE' and old.photo_asset_id is distinct from new.photo_asset_id
     and new.photo_asset_id is not null then
    insert into app_private.marketplace_driver_photo_cleanup(asset_id, owner_user_id)
    select a.id, a.owner_user_id from public.media_assets a
    where a.id = old.photo_asset_id and a.owner_user_id = new.user_id
      and a.project_id = new.project_id and a.asset_kind = 'driver_photo'
      and a.storage_bucket = 'marketplace-media' and a.status = 'available'
    on conflict (asset_id) do nothing;
  end if;
  return new;
end;
$$;

create trigger queue_replaced_driver_photo
after insert or update of photo_asset_id on public.driver_profiles
for each row execute function app_private.queue_replaced_marketplace_driver_photo();

create function public.replace_my_marketplace_driver_photo(
  expected_photo_asset_id uuid, target_photo_asset_id uuid
)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  actor uuid := auth.uid();
  driver public.driver_profiles%rowtype;
begin
  if actor is null then
    raise exception 'AUTHENTICATION_REQUIRED' using errcode = '42501';
  end if;

  select d.* into driver
  from public.driver_profiles d
  join public.projects p on p.id = d.project_id and p.slug = 'tuktuk-control'
  where d.user_id = actor
  for update of d;

  if not found or driver.status = 'suspended' then
    raise exception 'DRIVER_PHOTO_UPDATE_NOT_ALLOWED' using errcode = '42501';
  end if;

  if driver.photo_asset_id is distinct from expected_photo_asset_id
     and driver.photo_asset_id is distinct from target_photo_asset_id then
    raise exception 'DRIVER_PHOTO_CHANGED' using errcode = '40001';
  end if;

  perform 1
    from public.media_assets a
    join storage.objects o on o.bucket_id = a.storage_bucket and o.name = a.storage_path
    where a.id = target_photo_asset_id and a.project_id = driver.project_id
      and a.owner_user_id = actor and a.asset_kind = 'driver_photo'
      and a.storage_bucket = 'marketplace-media' and a.status = 'available'
    for share of a;
  if not found then
    raise exception 'INVALID_DRIVER_PHOTO' using errcode = '22023';
  end if;

  if driver.photo_asset_id is distinct from target_photo_asset_id then
    update public.driver_profiles
    set photo_asset_id = target_photo_asset_id, updated_at = now()
    where project_id = driver.project_id and user_id = actor;

    update public.marketplace_registration_drafts
    set fields = fields - 'driver_photo_id', updated_at = now()
    where project_id = driver.project_id and user_id = actor and scope = 'driver'
      and fields ? 'driver_photo_id';
  end if;

  return public.get_my_marketplace_onboarding_v2();
end;
$$;

create function public.claim_my_marketplace_driver_photo_cleanup(reconcile_only boolean default false)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  actor uuid := auth.uid();
  asset public.media_assets%rowtype;
  paths text[] := '{}';
begin
  if actor is null then
    raise exception 'AUTHENTICATION_REQUIRED' using errcode = '42501';
  end if;

  for asset in
    select a.* from app_private.marketplace_driver_photo_cleanup q
    join public.media_assets a on a.id = q.asset_id and a.owner_user_id = q.owner_user_id
    join public.projects p on p.id = a.project_id and p.slug = 'tuktuk-control'
    where q.owner_user_id = actor and a.asset_kind = 'driver_photo'
      and a.storage_bucket = 'marketplace-media' and a.status in ('available', 'unavailable')
      and not app_private.marketplace_driver_photo_is_referenced(a.id)
      and (not reconcile_only or (a.status = 'unavailable' and not exists (
        select 1 from storage.objects o where o.bucket_id = a.storage_bucket and o.name = a.storage_path
      )))
    order by q.queued_at, q.asset_id
    limit 20 for update of a skip locked
  loop
    -- Recheck in a new statement after acquiring the asset lock.
    if app_private.marketplace_driver_photo_is_referenced(asset.id) then continue; end if;
    if not exists (
      select 1 from storage.objects o where o.bucket_id = asset.storage_bucket and o.name = asset.storage_path
    ) then
      update public.media_assets set status = 'deleted', updated_at = now() where id = asset.id;
      delete from app_private.marketplace_driver_photo_cleanup where asset_id = asset.id;
    else
      if asset.status = 'available' then
        update public.media_assets set status = 'unavailable', updated_at = now() where id = asset.id;
      end if;
      paths := array_append(paths, asset.storage_path);
    end if;
  end loop;
  return jsonb_build_object('paths', paths);
end;
$$;

create function app_private.can_remove_marketplace_driver_photo(target_bucket text, target_path text)
returns boolean language sql stable security definer set search_path = '' as $$
  select target_bucket = 'marketplace-media' and exists (
    select 1 from public.media_assets a
    join app_private.marketplace_driver_photo_cleanup q on q.asset_id = a.id
    join public.projects p on p.id = a.project_id and p.slug = 'tuktuk-control'
    where q.owner_user_id = auth.uid() and a.owner_user_id = q.owner_user_id
      and a.storage_bucket = target_bucket and a.storage_path = target_path
      and a.asset_kind = 'driver_photo' and a.status = 'unavailable'
      and not app_private.marketplace_driver_photo_is_referenced(a.id)
  );
$$;

-- Storage remove requires both SELECT and DELETE permissions.
create policy "owner reads retired driver photos for cleanup"
on storage.objects for select to authenticated
using (bucket_id = 'marketplace-media'
       and app_private.can_remove_marketplace_driver_photo(bucket_id, name));

create policy "owner removes retired driver photos"
on storage.objects for delete to authenticated
using (bucket_id = 'marketplace-media'
       and app_private.can_remove_marketplace_driver_photo(bucket_id, name));

revoke all on function app_private.marketplace_driver_photo_is_referenced(uuid),
  app_private.guard_marketplace_driver_photo_reference(),
  app_private.queue_replaced_marketplace_driver_photo()
  from public, anon, authenticated;
revoke all on function public.replace_my_marketplace_driver_photo(uuid, uuid),
  public.claim_my_marketplace_driver_photo_cleanup(boolean),
  app_private.can_remove_marketplace_driver_photo(text, text)
  from public, anon;
grant execute on function public.replace_my_marketplace_driver_photo(uuid, uuid),
  public.claim_my_marketplace_driver_photo_cleanup(boolean),
  app_private.can_remove_marketplace_driver_photo(text, text)
  to authenticated;


-- Trusted server worker: bounded daily recovery, independent of app sessions.
-- No user-supplied asset IDs/paths; no direct writes to storage.objects.
create function public.claim_marketplace_driver_photo_cleanup_service(reconcile_only boolean default false)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  asset public.media_assets%rowtype;
  paths text[] := '{}';
  seeded integer := 0;
  reconciled integer := 0;
  reconciled_paths text[] := '{}';
begin
  if not reconcile_only then
    -- Recover historical photos only when a newer, available profile photo
    -- has been confirmed and is physically present. Old unfinished uploads
    -- have a 24-hour grace period; current or newer drafts are never selected.
    insert into app_private.marketplace_driver_photo_cleanup(asset_id, owner_user_id)
    select a.id, a.owner_user_id
    from public.media_assets a
    join public.projects p on p.id = a.project_id and p.slug = 'tuktuk-control'
    join public.driver_profiles d on d.project_id = a.project_id and d.user_id = a.owner_user_id
    join public.media_assets current_photo on current_photo.id = d.photo_asset_id
      and current_photo.project_id = d.project_id and current_photo.owner_user_id = d.user_id
      and current_photo.asset_kind = 'driver_photo' and current_photo.status = 'available'
    where a.asset_kind = 'driver_photo' and a.storage_bucket = 'marketplace-media'
      and a.id <> current_photo.id and a.created_at < current_photo.created_at
      and (a.status = 'available' or (a.status = 'pending' and a.updated_at < now() - interval '24 hours'))
      and split_part(a.storage_path, '/', 1) = a.owner_user_id::text
      and a.storage_path ~ '^[0-9a-f-]{36}/[0-9a-f-]{36}[.](jpg|png|webp)$'
      and exists (select 1 from storage.objects o where o.bucket_id = a.storage_bucket and o.name = a.storage_path)
      and exists (select 1 from storage.objects o where o.bucket_id = current_photo.storage_bucket and o.name = current_photo.storage_path)
      and not exists (select 1 from app_private.marketplace_driver_photo_cleanup q where q.asset_id = a.id)
      and not app_private.marketplace_driver_photo_is_referenced(a.id)
    order by a.created_at, a.id
    limit 100
    on conflict (asset_id) do nothing;
    get diagnostics seeded = row_count;
  end if;

  for asset in
    select a.* from app_private.marketplace_driver_photo_cleanup q
    join public.media_assets a on a.id = q.asset_id and a.owner_user_id = q.owner_user_id
    join public.projects p on p.id = a.project_id and p.slug = 'tuktuk-control'
    where a.asset_kind = 'driver_photo' and a.storage_bucket = 'marketplace-media'
      and split_part(a.storage_path, '/', 1) = a.owner_user_id::text
      and a.storage_path ~ '^[0-9a-f-]{36}/[0-9a-f-]{36}[.](jpg|png|webp)$'
      and (a.status in ('available', 'unavailable') or
           (a.status = 'pending' and a.updated_at < now() - interval '24 hours'))
      and not app_private.marketplace_driver_photo_is_referenced(a.id)
      and (not reconcile_only or (a.status = 'unavailable' and not exists (
        select 1 from storage.objects o where o.bucket_id = a.storage_bucket and o.name = a.storage_path)))
    order by q.queued_at, q.asset_id
    limit 50 for update of a skip locked
  loop
    -- Recheck after acquiring the same asset lock used by reference guards
    -- and upload finalization. Retirement makes the old asset non-reusable.
    if app_private.marketplace_driver_photo_is_referenced(asset.id) then continue; end if;
    if not exists (
      select 1 from storage.objects o where o.bucket_id = asset.storage_bucket and o.name = asset.storage_path
    ) then
      update public.media_assets set status = 'deleted', updated_at = now() where id = asset.id;
      delete from app_private.marketplace_driver_photo_cleanup where asset_id = asset.id;
      reconciled := reconciled + 1;
      reconciled_paths := array_append(reconciled_paths, asset.storage_path);
    elsif not reconcile_only then
      if asset.status <> 'unavailable' then
        update public.media_assets set status = 'unavailable', updated_at = now() where id = asset.id;
      end if;
      paths := array_append(paths, asset.storage_path);
    end if;
  end loop;
  return jsonb_build_object('paths', paths, 'seeded', seeded, 'reconciled', reconciled,
                            'reconciled_paths', reconciled_paths);
end;
$$;
revoke all on function public.claim_marketplace_driver_photo_cleanup_service(boolean)
  from public, anon, authenticated;
grant execute on function public.claim_marketplace_driver_photo_cleanup_service(boolean)
  to service_role;

commit;

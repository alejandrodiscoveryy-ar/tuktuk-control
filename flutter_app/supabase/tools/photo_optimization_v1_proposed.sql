-- Lossless maintenance: stage a new JPEG via the Storage API before any metadata switch.
-- Preserve the original, stable asset ID, owner and old upload idempotency key.
begin;
create table app_private.marketplace_photo_optimization_v1(
 asset_id uuid primary key references public.media_assets(id) on delete cascade,
 original_path text not null unique,
 original_sha256 text not null check(original_sha256 ~ '^[a-f0-9]{64}$'),
 original_bytes bigint not null check(original_bytes>0),
 optimized_path text not null unique,
 optimized_sha256 text not null check(optimized_sha256 ~ '^[a-f0-9]{64}$'),
 optimized_bytes bigint not null check(optimized_bytes>0 and optimized_bytes*100<=original_bytes*95),
 optimized_at timestamptz not null default clock_timestamp(),
 original_removed_at timestamptz,
 check(original_path<>optimized_path)
);
alter table app_private.marketplace_photo_optimization_v1 enable row level security;
revoke all on app_private.marketplace_photo_optimization_v1 from public,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION app_private.marketplace_media_path_is_owned(target_bucket text, target_path text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select auth.uid() is not null and exists (
    select 1 from public.media_assets a join public.projects p on p.id=a.project_id and p.slug='tuktuk-control'
    where a.owner_user_id=auth.uid() and a.storage_bucket=target_bucket and a.storage_path=target_path
      and a.status in ('pending','available')
  ) or (auth.uid() is not null and target_bucket='marketplace-media' and exists (
    select 1 from app_private.marketplace_photo_optimization_v1 h
    join public.media_assets a on a.id=h.asset_id and a.storage_path=h.optimized_path
    join public.projects p on p.id=a.project_id and p.slug='tuktuk-control'
    where h.original_path=target_path and h.original_removed_at is null
      and a.owner_user_id=auth.uid() and a.storage_bucket=target_bucket
      and a.status='available'
  ));
$function$;
CREATE OR REPLACE FUNCTION public.prepare_my_marketplace_media_upload(target_asset_kind text, target_mime_type text, target_byte_size bigint, target_extension text, target_sha256 text, target_idempotency_key uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare actor uuid:=auth.uid(); pid uuid; kind text:=lower(btrim(target_asset_kind));
  mime text:=lower(btrim(target_mime_type)); ext text:=lower(btrim(target_extension));
  expected_ext text; asset public.media_assets%rowtype; path text;
begin
 if actor is null then raise exception 'AUTHENTICATION_REQUIRED' using errcode='42501'; end if;
 if target_idempotency_key is null then raise exception 'IDEMPOTENCY_KEY_REQUIRED' using errcode='22023'; end if;
 if kind not in ('driver_photo','vehicle_photo') then raise exception 'INVALID_MEDIA_ASSET_KIND' using errcode='22023'; end if;
 if mime not in ('image/jpeg','image/png','image/webp') or target_byte_size is null or target_byte_size<1 or target_byte_size>5242880 then raise exception 'INVALID_MEDIA_UPLOAD' using errcode='22023'; end if;
 expected_ext:=case mime when 'image/jpeg' then 'jpg' when 'image/png' then 'png' else 'webp' end;
 if ext<>expected_ext or target_sha256 !~ '^[0-9a-fA-F]{64}$' then raise exception 'INVALID_MEDIA_UPLOAD' using errcode='22023'; end if;
 select id into pid from public.projects where slug='tuktuk-control';
 path:=actor::text||'/'||target_idempotency_key::text||'.'||expected_ext;
 -- Preserve idempotent retries from older clients after a lossless relocation.
 select a.* into asset from public.media_assets a
 join app_private.marketplace_photo_optimization_v1 h on h.asset_id=a.id and h.optimized_path=a.storage_path
 where a.project_id=pid and a.storage_bucket='marketplace-media' and h.original_path=path
 for update of a;
 if found then
   if asset.owner_user_id<>actor or asset.asset_kind<>kind or asset.mime_type<>mime or
      not exists(select 1 from app_private.marketplace_photo_optimization_v1 h where h.asset_id=asset.id
       and h.original_path=path and h.original_bytes=target_byte_size and h.original_sha256=lower(target_sha256))
   then raise exception 'IDEMPOTENCY_KEY_REUSED_WITH_DIFFERENT_OPERATION' using errcode='22023'; end if;
   return jsonb_build_object('asset_id',asset.id,'storage_bucket',asset.storage_bucket,'storage_path',asset.storage_path,'status',asset.status);
 end if;
 select * into asset from public.media_assets where project_id=pid and storage_bucket='marketplace-media' and storage_path=path for update;
 if found then
   if asset.owner_user_id<>actor or asset.asset_kind<>kind or asset.mime_type<>mime or asset.byte_size<>target_byte_size or asset.sha256<>lower(target_sha256) then raise exception 'IDEMPOTENCY_KEY_REUSED_WITH_DIFFERENT_OPERATION' using errcode='22023'; end if;
   return jsonb_build_object('asset_id',asset.id,'storage_bucket',asset.storage_bucket,'storage_path',asset.storage_path,'status',asset.status);
 end if;
 insert into public.media_assets(project_id,owner_user_id,asset_kind,storage_bucket,storage_path,mime_type,byte_size,sha256,status)
 values(pid,actor,kind,'marketplace-media',path,mime,target_byte_size,lower(target_sha256),'pending') returning * into asset;
 return jsonb_build_object('asset_id',asset.id,'storage_bucket',asset.storage_bucket,'storage_path',asset.storage_path,'status',asset.status);
end;
$function$;

create function public.apply_marketplace_photo_optimization_v1(
 target_asset_id uuid, expected_path text, expected_sha text, expected_size bigint,
 replacement_path text, replacement_sha text, replacement_size bigint
) returns jsonb language plpgsql security definer set search_path='' as $$
declare a public.media_assets%rowtype;
begin
 if (auth.jwt()->>'role') is distinct from 'service_role' then
   raise exception 'SERVICE_REQUIRED' using errcode='42501';
 end if;
 if target_asset_id is null or expected_path is null or replacement_path is null or
    expected_sha is null or replacement_sha is null or expected_size is null or replacement_size is null or
    expected_sha !~ '^[a-f0-9]{64}$' or replacement_sha !~ '^[a-f0-9]{64}$' or expected_sha=replacement_sha or
    expected_size<1 or expected_size>1000000 or replacement_size<1 or replacement_size*100>expected_size*95 or
    replacement_path=expected_path
 then return jsonb_build_object('applied',false,'reason','invalid'); end if;
 -- Avoid waiting on or interrupting live photo changes. Prevent a newly created protected reference
 -- from racing the final eligibility check. Locks exist only for this short metadata transaction.
 begin
   lock table public.driver_profiles, public.vehicles, public.marketplace_registration_drafts,
     app_private.marketplace_driver_promo_profiles, app_private.marketplace_impulsa_applications,
     app_private.marketplace_driver_identity_reviews, app_private.marketplace_driver_photo_cleanup in share mode nowait;
   select m.* into a from public.media_assets m join public.projects p on p.id=m.project_id and p.slug='tuktuk-control'
   where m.id=target_asset_id for update of m nowait;
 exception when lock_not_available then
   return jsonb_build_object('applied',false,'reason','busy');
 end;
 if a.id is null or a.asset_kind not in ('driver_photo','vehicle_photo') or a.owner_user_id is null
    or a.status<>'available' or a.storage_bucket<>'marketplace-media' or a.mime_type<>'image/jpeg'
    or a.storage_path is distinct from expected_path or a.sha256 is distinct from expected_sha
    or a.byte_size is distinct from expected_size or a.updated_at>=now()-interval '24 hours'
    or expected_path !~ '^[0-9a-f-]{36}/[0-9a-f-]{36}[.]jpg$'
    or replacement_path !~ '^[0-9a-f-]{36}/[0-9a-f-]{36}[.]jpg$'
    or split_part(expected_path,'/',1)<>a.owner_user_id::text
    or split_part(replacement_path,'/',1)<>a.owner_user_id::text
    or exists(select 1 from app_private.marketplace_photo_optimization_v1 h where h.asset_id=a.id or h.original_path=replacement_path or h.optimized_path=replacement_path)
    or not ((a.asset_kind='driver_photo' and exists(select 1 from public.driver_profiles d where d.photo_asset_id=a.id and d.project_id=a.project_id and d.user_id=a.owner_user_id))
      or (a.asset_kind='vehicle_photo' and exists(select 1 from public.vehicles v where v.main_photo_asset_id=a.id and v.project_id=a.project_id and v.deleted_at is null)))
    or exists(select 1 from app_private.marketplace_driver_promo_profiles p where p.consent_photo_asset_id=a.id)
    or exists(select 1 from app_private.marketplace_impulsa_applications i where a.id in(i.submitted_photo_asset_id,i.identity_front_asset_id,i.identity_back_asset_id))
    or exists(select 1 from app_private.marketplace_driver_identity_reviews r where a.id in(r.identity_front_asset_id,r.identity_back_asset_id))
    or exists(select 1 from public.driver_profiles d where a.id in(d.identity_front_asset_id,d.identity_back_asset_id))
    or exists(select 1 from public.marketplace_registration_drafts d where a.id::text in(d.fields->>'driver_photo_id',d.fields->>'vehicle_photo_id',d.fields->>'identity_front_id',d.fields->>'identity_back_id'))
    or exists(select 1 from app_private.marketplace_driver_photo_cleanup q where q.asset_id=a.id)
    or exists(select 1 from public.media_assets b where b.id<>a.id and b.storage_bucket='marketplace-media' and b.storage_path in(expected_path,replacement_path))
    or not exists(select 1 from storage.objects o where o.bucket_id='marketplace-media' and o.name=expected_path and o.metadata->>'mimetype'='image/jpeg' and o.metadata->>'size'=expected_size::text)
    or not exists(select 1 from storage.objects o where o.bucket_id='marketplace-media' and o.name=replacement_path and o.metadata->>'mimetype'='image/jpeg' and o.metadata->>'size'=replacement_size::text)
 then return jsonb_build_object('applied',false,'reason','source_changed_or_protected'); end if;
 -- Stop applying new optimizations at the existing 70% preventive connection threshold.
 if (select count(*) from pg_catalog.pg_stat_activity where backend_type='client backend')>=0.7*current_setting('max_connections')::int
 then return jsonb_build_object('applied',false,'reason','connection_pressure'); end if;
 insert into app_private.marketplace_photo_optimization_v1(asset_id,original_path,original_sha256,original_bytes,optimized_path,optimized_sha256,optimized_bytes)
 values(a.id,expected_path,expected_sha,expected_size,replacement_path,replacement_sha,replacement_size);
 update public.media_assets m set storage_path=replacement_path,sha256=replacement_sha,byte_size=replacement_size
 where m.id=a.id;
 return jsonb_build_object('applied',true,'saved_bytes',expected_size-replacement_size);
end;
$$;
revoke all on function public.apply_marketplace_photo_optimization_v1(uuid,text,text,bigint,text,text,bigint) from public,anon,authenticated;
grant execute on function public.apply_marketplace_photo_optimization_v1(uuid,text,text,bigint,text,text,bigint) to service_role;
commit;

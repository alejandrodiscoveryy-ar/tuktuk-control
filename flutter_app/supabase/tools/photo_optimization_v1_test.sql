\set ON_ERROR_STOP on
create role anon;
create role authenticated;
create role service_role;
create schema auth;
create schema app_private;
create schema storage;
create function auth.uid() returns uuid language sql stable as $$select nullif(current_setting('test.actor',true),'')::uuid$$;
create function auth.jwt() returns jsonb language sql stable as $$select jsonb_build_object('role',current_setting('test.role',true))$$;
create table public.projects(id uuid primary key,slug text unique);
create table public.media_assets(id uuid primary key default gen_random_uuid(),project_id uuid not null,owner_user_id uuid,asset_kind text,storage_bucket text,storage_path text,mime_type text,byte_size bigint,sha256 text,status text,updated_at timestamptz default now()-interval '2 days', unique(project_id,storage_bucket,storage_path));
create table public.driver_profiles(project_id uuid,user_id uuid,photo_asset_id uuid,identity_front_asset_id uuid,identity_back_asset_id uuid);
create table public.vehicles(project_id uuid,main_photo_asset_id uuid,deleted_at timestamptz);
create table public.marketplace_registration_drafts(project_id uuid,user_id uuid,fields jsonb);
create table app_private.marketplace_driver_promo_profiles(consent_photo_asset_id uuid);
create table app_private.marketplace_impulsa_applications(submitted_photo_asset_id uuid,identity_front_asset_id uuid,identity_back_asset_id uuid);
create table app_private.marketplace_driver_identity_reviews(identity_front_asset_id uuid,identity_back_asset_id uuid);
create table app_private.marketplace_driver_photo_cleanup(asset_id uuid);
create table storage.objects(bucket_id text,name text,metadata jsonb,primary key(bucket_id,name));
insert into public.projects values('00000000-0000-0000-0000-000000000001','tuktuk-control');
insert into public.media_assets(id,project_id,owner_user_id,asset_kind,storage_bucket,storage_path,mime_type,byte_size,sha256,status)
values('00000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000003','driver_photo','marketplace-media','00000000-0000-0000-0000-000000000003/00000000-0000-0000-0000-000000000004.jpg','image/jpeg',100000,repeat('a',64),'available');
insert into public.driver_profiles(project_id,user_id,photo_asset_id) values('00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000003','00000000-0000-0000-0000-000000000002');
insert into storage.objects values
('marketplace-media','00000000-0000-0000-0000-000000000003/00000000-0000-0000-0000-000000000004.jpg','{"mimetype":"image/jpeg","size":100000}'),
('marketplace-media','00000000-0000-0000-0000-000000000003/00000000-0000-0000-0000-000000000005.jpg','{"mimetype":"image/jpeg","size":90000}');
\ir photo_optimization_v1_proposed.sql
do $$
declare r jsonb; aid uuid:='00000000-0000-0000-0000-000000000002'; uid uuid:='00000000-0000-0000-0000-000000000003'; op text:=uid::text||'/00000000-0000-0000-0000-000000000004.jpg'; np text:=uid::text||'/00000000-0000-0000-0000-000000000005.jpg';
begin
 assert not has_function_privilege('authenticated','public.apply_marketplace_photo_optimization_v1(uuid,text,text,bigint,text,text,bigint)','EXECUTE');
 assert not has_function_privilege('anon','public.apply_marketplace_photo_optimization_v1(uuid,text,text,bigint,text,text,bigint)','EXECUTE');
 assert has_function_privilege('service_role','public.apply_marketplace_photo_optimization_v1(uuid,text,text,bigint,text,text,bigint)','EXECUTE');
 perform set_config('test.role','authenticated',true);
 begin
  perform public.apply_marketplace_photo_optimization_v1(aid,op,repeat('a',64),100000,np,repeat('b',64),90000);
  raise exception 'unexpected unauthorized write';
 exception when insufficient_privilege then null; end;
 perform set_config('test.role','service_role',true);
 insert into app_private.marketplace_driver_promo_profiles values(aid);
 r:=public.apply_marketplace_photo_optimization_v1(aid,op,repeat('a',64),100000,np,repeat('b',64),90000);
 assert r->>'reason'='source_changed_or_protected',r::text;
 delete from app_private.marketplace_driver_promo_profiles where consent_photo_asset_id=aid;
 r:=public.apply_marketplace_photo_optimization_v1(aid,op,repeat('a',64),100000,np,repeat('b',64),97000);
 assert r->>'reason'='invalid',r::text;
 r:=public.apply_marketplace_photo_optimization_v1(aid,op,repeat('x',64),100000,np,repeat('b',64),90000);
 assert r->>'reason'='invalid',r::text;
 r:=public.apply_marketplace_photo_optimization_v1(aid,op,repeat('a',64),100000,np,repeat('b',64),90000);
 assert (r->>'applied')::boolean,r::text;
 assert (select storage_path=np and sha256=repeat('b',64) and byte_size=90000 from public.media_assets where id=aid);
 assert (select photo_asset_id=aid from public.driver_profiles where user_id=uid);
 assert exists(select 1 from storage.objects where name=op);
 assert exists(select 1 from app_private.marketplace_photo_optimization_v1 where asset_id=aid and original_path=op and optimized_path=np);
 perform set_config('test.actor',uid::text,true);
 assert app_private.marketplace_media_path_is_owned('marketplace-media',op);
 assert app_private.marketplace_media_path_is_owned('marketplace-media',np);
 r:=public.prepare_my_marketplace_media_upload('driver_photo','image/jpeg',100000,'jpg',repeat('a',64),'00000000-0000-0000-0000-000000000004');
 assert r->>'asset_id'=aid::text and r->>'storage_path'=np,r::text;
 perform set_config('test.actor','00000000-0000-0000-0000-000000000099',true);
 assert not app_private.marketplace_media_path_is_owned('marketplace-media',op);
 assert not app_private.marketplace_media_path_is_owned('marketplace-media',np);
 raise notice 'Production cutover contract passed: permission checks, protected references, minimum reduction, stable identity, original retained, idempotent retry, owner isolation';
end $$;

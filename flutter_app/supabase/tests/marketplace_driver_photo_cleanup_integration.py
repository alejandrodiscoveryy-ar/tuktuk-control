"""Exercise the actual photo migration against a dedicated disposable local PostgreSQL.
No production connection or physical Storage calls; storage.objects is a local fixture.
"""
import os
from pathlib import Path
from urllib.parse import urlsplit, urlunsplit
import uuid
import psycopg

url = os.environ["TEST_DATABASE_URL"]
parsed = urlsplit(url)
assert parsed.hostname in ("localhost", "127.0.0.1")
assert parsed.path == "/referral_validation_disposable"
assert parsed.username == "postgres"
with psycopg.connect(url, autocommit=True) as setup:
    setup.execute("CREATE DATABASE tuktuk_photo_cleanup_disposable")
target = urlunsplit(parsed._replace(path="/tuktuk_photo_cleanup_disposable"))
migration = Path(__file__).resolve().parents[1] / "migrations/20261206144500_marketplace_driver_photo_cleanup.sql"

with psycopg.connect(target, autocommit=True) as db:
    db.execute("""
      create schema auth;
      create schema storage;
      create schema app_private;
      do $$ begin
        if not exists(select 1 from pg_roles where rolname='authenticated') then create role authenticated nologin; end if;
        if not exists(select 1 from pg_roles where rolname='anon') then create role anon nologin; end if;
        if not exists(select 1 from pg_roles where rolname='service_role') then create role service_role nologin; end if;
      end $$;
      grant usage on schema public, auth, app_private, storage to authenticated, service_role;
      create function auth.uid() returns uuid language sql stable
        as $$select nullif(current_setting('test.actor',true),'')::uuid$$;
      create table public.projects(id uuid primary key, slug text unique);
      create table public.media_assets(id uuid primary key, project_id uuid, owner_user_id uuid,
        asset_kind text, storage_bucket text, storage_path text, status text,
        created_at timestamptz default now(), updated_at timestamptz default now());
      create table storage.objects(bucket_id text, name text, primary key(bucket_id,name));
      alter table storage.objects enable row level security;
      grant select, delete on storage.objects to authenticated;
      create table public.driver_profiles(project_id uuid, user_id uuid, status text,
        photo_asset_id uuid, identity_front_asset_id uuid, identity_back_asset_id uuid,
        updated_at timestamptz default now(), primary key(project_id,user_id));
      create table public.vehicles(main_photo_asset_id uuid);
      create table public.marketplace_registration_drafts(project_id uuid,user_id uuid,scope text,
        fields jsonb,updated_at timestamptz default now(),primary key(project_id,user_id,scope));
      create table app_private.marketplace_driver_promo_profiles(project_id uuid,consent_photo_asset_id uuid);
      create table app_private.marketplace_impulsa_applications(project_id uuid,submitted_photo_asset_id uuid,
        identity_front_asset_id uuid,identity_back_asset_id uuid);
      create table app_private.marketplace_driver_identity_reviews(project_id uuid,identity_front_asset_id uuid,
        identity_back_asset_id uuid);
      create function public.get_my_marketplace_onboarding_v2() returns jsonb language sql stable
      as $$select jsonb_build_object('driver_photo_asset_id',photo_asset_id) from public.driver_profiles
      where user_id=auth.uid()$$;
    """)
    project, owner, stranger = [str(uuid.uuid4()) for _ in range(3)]
    db.execute("insert into public.projects values(%s,'tuktuk-control')", (project,))
    def asset(age, status="available", kind="driver_photo", who=owner, physical=True, bucket="marketplace-media", shared=None):
        aid = str(uuid.uuid4())
        path = shared or f"{who}/{aid}.jpg"
        db.execute("""insert into public.media_assets values(%s,%s,%s,%s,%s,%s,%s,
                   now()-(%s * interval '1 day'),now()-(%s * interval '1 day'))""",
                   (aid,project,who,kind,bucket,path,status,age,age))
        if physical and not shared:
            db.execute("insert into storage.objects values(%s,%s)",(bucket,path))
        return aid,path
    current,cp=asset(3)
    next_id,np=asset(1)
    old,op=asset(7)
    pending,pp=asset(6,"pending")
    protected,ip=asset(8)
    consent,co=asset(9)
    draft,dp=asset(10)
    recent,rp=asset(0,"pending")
    identity,doc=asset(8,kind="identity_front",bucket="marketplace-identity")
    vehicle,vp=asset(8,kind="vehicle_photo")
    missing,mp=asset(8,"pending",physical=False)
    shared,sp=asset(8)
    duplicate,_=asset(8,who=stranger,shared=sp)
    foreign,fp=asset(4,who=stranger)
    db.execute("insert into public.driver_profiles(project_id,user_id,status,photo_asset_id) values(%s,%s,'active',%s)",(project,owner,current))
    db.execute("insert into app_private.marketplace_impulsa_applications values(%s,%s,null,null)",(project,protected))
    db.execute("insert into app_private.marketplace_driver_promo_profiles values(%s,%s)",(project,consent))
    db.execute("insert into public.marketplace_registration_drafts values(%s,%s,'driver',jsonb_build_object('driver_photo_id',%s::text),now())",(project,owner,draft))
    db.execute("insert into public.vehicles values(%s)",(vehicle,))
    db.execute(migration.read_text(encoding="utf-8"))

    def rpc(role, sql, args=(), actor=owner):
        db.execute("select set_config('test.actor',%s,false)",(actor,))
        db.execute("set role "+role)
        try:
            return db.execute(sql,args).fetchone()[0]
        finally:
            db.execute("reset role")

    def rejected(role, sql, args, marker):
        try:
            rpc(role,sql,args)
        except psycopg.Error as err:
            assert marker in str(err), str(err)
        else:
            raise AssertionError("unexpected success: "+marker)

    replace="select public.replace_my_marketplace_driver_photo(%s,%s)"
    claim="select public.claim_marketplace_driver_photo_cleanup_service(%s)"
    rejected("authenticated",claim,(False,),"permission denied")
    rejected("anon",claim,(False,),"permission denied")
    rejected("authenticated",replace,(current,foreign),"INVALID_DRIVER_PHOTO")
    rejected("authenticated",replace,(old,next_id),"DRIVER_PHOTO_CHANGED")
    assert rpc("authenticated",replace,(current,next_id))["driver_photo_asset_id"] == next_id
    assert rpc("authenticated",replace,(current,next_id))["driver_photo_asset_id"] == next_id
    assert db.execute("select photo_asset_id::text from public.driver_profiles").fetchone()[0] == next_id

    # Keep an outstanding draft reference to exercise independent protection.
    db.execute("update public.marketplace_registration_drafts set fields=jsonb_build_object('driver_photo_id',%s::text)",(draft,))
    result=rpc("service_role",claim,(False,))
    assert set(result["paths"]) == {cp,op,pp}, result
    assert result["reconciled"] == 0
    for aid in [current,old,pending]:
        assert db.execute("select status from public.media_assets where id=%s",(aid,)).fetchone()[0]=="unavailable"
    for aid in [next_id,protected,consent,draft,identity,vehicle,shared,duplicate,foreign]:
        assert db.execute("select status from public.media_assets where id=%s",(aid,)).fetchone()[0]=="available", aid
    assert db.execute("select status from public.media_assets where id=%s",(recent,)).fetchone()[0]=="pending"
    rejected("authenticated",replace,(next_id,old),"INVALID_DRIVER_PHOTO")
    assert rpc("service_role",claim,(True,))["reconciled"]==0
    # Simulate partial Storage API success solely on the disposable fixture.
    db.execute("delete from storage.objects where bucket_id='marketplace-media' and name=%s",(op,))
    reconciled=rpc("service_role",claim,(True,))
    assert reconciled["reconciled_paths"]==[op]
    assert db.execute("select status from public.media_assets where id=%s",(old,)).fetchone()[0]=="deleted"
    assert set(rpc("service_role",claim,(False,))["paths"])=={cp,pp}
    print("PASS: photo replacement, authorization, historical recovery, reference protection, exact partial reconciliation")

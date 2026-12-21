-- Release reference for Vrixora Admin/Supabase: apply schema explicitly there.
-- This reference does not configure a link or enable invitations.
-- Only the owning driver account can request the centrally configured URL.

CREATE TABLE app_private.tuktuk_conductor_group_config_v1 (
  project_id uuid PRIMARY KEY REFERENCES public.projects(id) ON DELETE CASCADE,
  invite_url text NOT NULL CHECK (
    invite_url ~ '^https://chat[.]whatsapp[.]com/[A-Za-z0-9_-]{16,64}$'
  ),
  enabled boolean NOT NULL DEFAULT false
);

ALTER TABLE app_private.tuktuk_conductor_group_config_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE app_private.tuktuk_conductor_group_config_v1
  FROM PUBLIC, anon, authenticated;

CREATE FUNCTION app_private.get_my_tuktuk_conductor_group_invite_v1()
RETURNS text
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT cfg.invite_url
  FROM app_private.tuktuk_conductor_group_config_v1 cfg
  JOIN public.projects prj
    ON prj.id = cfg.project_id AND prj.slug = 'tuktuk-control'
  WHERE cfg.enabled
    AND auth.uid() IS NOT NULL
    AND EXISTS (
      SELECT 1
      FROM public.driver_profiles d
      WHERE d.project_id = cfg.project_id
        AND d.user_id = auth.uid()
        AND d.status = 'active'
    )
$$;
REVOKE ALL ON FUNCTION app_private.get_my_tuktuk_conductor_group_invite_v1()
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION app_private.get_my_tuktuk_conductor_group_invite_v1()
  TO authenticated;

CREATE FUNCTION public.get_my_tuktuk_conductor_group_invite_v1()
RETURNS text
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = ''
AS $$
  SELECT app_private.get_my_tuktuk_conductor_group_invite_v1()
$$;
REVOKE ALL ON FUNCTION public.get_my_tuktuk_conductor_group_invite_v1()
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_my_tuktuk_conductor_group_invite_v1()
  TO authenticated;

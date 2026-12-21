-- Release reference for Vrixora Admin/Supabase. Apply after v1 schema.
-- Widen only the current user's TukTuk profile predicate. No config or grants change.
CREATE OR REPLACE FUNCTION app_private.get_my_tuktuk_conductor_group_invite_v1()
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
        AND d.status <> 'suspended'
    )
$$;

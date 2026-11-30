-- Read-only candidate. Preserve existing RPC signature, permissions and financial rules.
BEGIN;
SET LOCAL lock_timeout='3s';
DO $guard$ BEGIN
 IF md5(pg_get_functiondef('public.get_my_marketplace_wallet_transition_v1()'::regprocedure)) <> '3ca214b88936168981beedee313cbae4' THEN RAISE EXCEPTION 'WELCOME_CREDIT_BASE_DRIFT'; END IF;
END $guard$;
CREATE OR REPLACE FUNCTION public.get_my_marketplace_wallet_transition_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE actor uuid:=auth.uid(); pid uuid; summary jsonb;
BEGIN
 IF actor IS NULL THEN RAISE EXCEPTION 'AUTHENTICATION_REQUIRED' USING ERRCODE='42501'; END IF;
 SELECT id INTO pid FROM public.projects WHERE slug='tuktuk-control';
 IF NOT EXISTS(SELECT 1 FROM public.driver_profiles d WHERE d.project_id=pid AND d.user_id=actor) THEN RAISE EXCEPTION 'DRIVER_NOT_FOUND' USING ERRCODE='42501'; END IF;
 summary:=app_private.wallet_transition_summary(pid,actor);
 RETURN summary || jsonb_build_object('welcome_credit_available',
   coalesce((summary->>'credit_available')::boolean,false)
   AND EXISTS(SELECT 1 FROM public.driver_profiles d WHERE d.project_id=pid AND d.user_id=actor AND d.status='active')
   AND NOT EXISTS(SELECT 1 FROM public.topups t WHERE t.project_id=pid AND t.user_id=actor AND (t.confirmed_at IS NOT NULL OR t.status='confirmed'))
   AND NOT EXISTS(SELECT 1 FROM public.wallet_transactions t WHERE t.project_id=pid AND t.user_id=actor AND t.transaction_type='topup')
   AND NOT EXISTS(SELECT 1 FROM public.wallets w WHERE w.project_id=pid AND w.user_id=actor AND w.initial_deposit_confirmed_at IS NOT NULL));
END $function$;
COMMIT;

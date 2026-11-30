-- Read-only candidate. Existing wallet and transition RPCs remain unchanged.
BEGIN;
SET LOCAL lock_timeout='3s';
CREATE FUNCTION public.get_my_marketplace_welcome_offer_v1()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path='' AS $function$
DECLARE actor uuid:=auth.uid(); pid uuid; driver_state text; credit_limit numeric; offer_state text; summary jsonb;
BEGIN
 IF actor IS NULL THEN RAISE EXCEPTION 'AUTHENTICATION_REQUIRED' USING ERRCODE='42501'; END IF;
 SELECT p.id, w.credit_limit_cup INTO pid, credit_limit
 FROM public.projects p JOIN app_private.marketplace_wallet_transition_policy w ON w.project_id=p.id
 JOIN public.project_marketplace_financial_settings f ON f.project_id=p.id
 WHERE p.slug='tuktuk-control' AND w.engine_ready AND w.activated_at IS NOT NULL
 AND w.credit_enabled AND w.credit_limit_cup>0 AND f.commission_enabled;
 IF pid IS NULL THEN RETURN jsonb_build_object('offer_state','hidden'); END IF;
 SELECT d.status INTO driver_state FROM public.driver_profiles d WHERE d.project_id=pid AND d.user_id=actor;
 IF driver_state IS NOT NULL AND driver_state NOT IN ('active','incomplete') THEN RETURN jsonb_build_object('offer_state','hidden'); END IF;
 IF driver_state='active' THEN
   summary:=public.get_my_marketplace_wallet_transition_v1();
   IF NOT coalesce((summary->>'welcome_credit_available')::boolean,false) THEN RETURN jsonb_build_object('offer_state','hidden'); END IF;
   RETURN jsonb_build_object('offer_state','available','credit_limit_cup',summary->'credit_limit_cup');
 END IF;
 IF app_private.wallet_debt(pid,actor)<>0 OR NOT app_private.wallet_credit_unused(pid,actor)
 OR EXISTS(SELECT 1 FROM public.commission_reservations r WHERE r.project_id=pid AND r.user_id=actor AND r.status='open')
 OR EXISTS(SELECT 1 FROM public.topups t WHERE t.project_id=pid AND t.user_id=actor AND (t.confirmed_at IS NOT NULL OR t.status='confirmed'))
 OR EXISTS(SELECT 1 FROM public.wallet_transactions t WHERE t.project_id=pid AND t.user_id=actor AND t.transaction_type='topup')
 OR EXISTS(SELECT 1 FROM public.wallets w WHERE w.project_id=pid AND w.user_id=actor AND w.initial_deposit_confirmed_at IS NOT NULL)
 THEN RETURN jsonb_build_object('offer_state','hidden'); END IF;
 offer_state:=CASE WHEN driver_state='incomplete' THEN 'complete_registration' ELSE 'register' END;
 RETURN jsonb_build_object('offer_state',offer_state,'credit_limit_cup',credit_limit);
END $function$;
REVOKE ALL ON FUNCTION public.get_my_marketplace_welcome_offer_v1() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.get_my_marketplace_welcome_offer_v1() TO authenticated;
COMMIT;

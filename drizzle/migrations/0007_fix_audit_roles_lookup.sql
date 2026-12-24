CREATE OR REPLACE FUNCTION public.write_transaction_audit(p_record_type text, p_record_id uuid, p_action text, p_entity text, p_summary text, p_old_values jsonb DEFAULT NULL::jsonb, p_new_values jsonb DEFAULT NULL::jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_user_id UUID;
  v_user_email TEXT;
  v_user_roles TEXT[];
BEGIN
  v_user_id := auth.uid();
  SELECT email INTO v_user_email FROM public.profiles WHERE id = v_user_id;
  SELECT ARRAY_AGG(role::text) INTO v_user_roles FROM public.user_roles WHERE user_id = v_user_id;

  INSERT INTO public.transaction_audit_log(
    record_type,
    record_id,
    action,
    entity,
    summary,
    old_values,
    new_values,
    actor_id,
    actor_email,
    actor_roles
  ) VALUES (
    p_record_type,
    p_record_id,
    p_action,
    p_entity,
    p_summary,
    p_old_values,
    p_new_values,
    v_user_id,
    v_user_email,
    v_user_roles
  );
END;
$function$;
CREATE OR REPLACE FUNCTION public.complete_cooking(p_cooker_operation_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_operation public.cooker_operations;
  v_event_at timestamptz := now();
  v_batch_number integer;
  v_batch_id uuid;
BEGIN
  IF NOT public.is_staff(auth.uid()) THEN
    RAISE EXCEPTION 'Only mill staff can do this';
  END IF;
  SELECT * INTO v_operation FROM public.cooker_operations WHERE id = p_cooker_operation_id FOR UPDATE;
  IF NOT FOUND OR v_operation.status <> 'cooking' THEN RAISE EXCEPTION 'Cooker operation is not cooking'; END IF;
  UPDATE public.cooker_runs SET ended_at = v_event_at WHERE cooker_operation_id = p_cooker_operation_id AND ended_at IS NULL;
  SELECT id INTO v_batch_id
  FROM public.cooked_plant_batches
  WHERE cooker_operation_id = p_cooker_operation_id;
  IF v_batch_id IS NULL THEN
    SELECT nextval('public.cooked_plant_batch_seq') INTO v_batch_number;
    INSERT INTO public.cooked_plant_batches(
      cooker_operation_id, paddy_batch_id, dried_plant_batch_id, batch_number, total_quantity,
      remaining_quantity, process, process_done, variety
    ) VALUES (
      p_cooker_operation_id, v_operation.paddy_batch_id, v_operation.dried_plant_batch_id, v_batch_number,
      v_operation.quantity, v_operation.quantity,
      v_operation.process, v_operation.process_done, COALESCE(v_operation.source_variety, 'Unknown')
    ) RETURNING id INTO v_batch_id;
  END IF;

  UPDATE public.cooker_operations SET status = 'completed', cooking_completed_at = v_event_at, updated_at = v_event_at WHERE id = p_cooker_operation_id;
  UPDATE public.storage_places SET activity_status = 'holding' WHERE id = v_operation.cooker_id;
  RETURN true;
END;
$function$;

CREATE OR REPLACE FUNCTION public.complete_cooker_issue(p_cooker_operation_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_operation public.cooker_operations;
  v_source record;
  v_source_qty numeric;
  v_cooker_qty numeric;
  v_cooker_capacity numeric;
  v_pending_source_qty numeric;
  v_pending_cooker_qty numeric;
  v_event_at timestamptz := now();
BEGIN
  IF NOT public.is_staff(auth.uid()) THEN
    RAISE EXCEPTION 'Only mill staff can do this';
  END IF;
  SELECT * INTO v_operation
  FROM public.cooker_operations
  WHERE id = p_cooker_operation_id
    AND status = 'issued'
    AND transfer_completed_at IS NULL
  FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Cooker issue is not pending transfer'; END IF;

  SELECT quantity, capacity INTO v_cooker_qty, v_cooker_capacity
  FROM public.storage_places
  WHERE id = v_operation.cooker_id AND type IN ('cooker', 'boiler')
  FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Cooker not found'; END IF;

  SELECT COALESCE(SUM(operation.quantity), 0)
  INTO v_pending_cooker_qty
  FROM public.cooker_operations AS operation
  WHERE operation.cooker_id = v_operation.cooker_id
    AND operation.status = 'issued'
    AND operation.transfer_completed_at IS NULL
    AND operation.id <> p_cooker_operation_id;
  IF v_cooker_capacity IS NOT NULL
     AND COALESCE(v_cooker_qty, 0) + v_pending_cooker_qty + v_operation.quantity > v_cooker_capacity THEN
    RAISE EXCEPTION 'Cooker does not have enough unreserved capacity';
  END IF;

  FOR v_source IN
    SELECT source_paddy_silo_id, quantity
    FROM public.cooker_operation_sources
    WHERE cooker_operation_id = p_cooker_operation_id
    ORDER BY source_paddy_silo_id
  LOOP
    SELECT quantity INTO v_source_qty
    FROM public.storage_places
    WHERE id = v_source.source_paddy_silo_id
      AND type IN ('paddy_silo', 'mill_paddy_silo')
    FOR UPDATE;
    IF NOT FOUND THEN RAISE EXCEPTION 'Source Paddy Silo not found'; END IF;

    SELECT COALESCE(SUM(source.quantity), 0)
    INTO v_pending_source_qty
    FROM public.cooker_operation_sources AS source
    JOIN public.cooker_operations AS operation ON operation.id = source.cooker_operation_id
    WHERE source.source_paddy_silo_id = v_source.source_paddy_silo_id
      AND operation.status = 'issued'
      AND operation.transfer_completed_at IS NULL
      AND operation.id <> p_cooker_operation_id;
    IF COALESCE(v_source_qty, 0) < v_source.quantity
       OR COALESCE(v_source_qty, 0) - v_source.quantity < v_pending_source_qty THEN
      RAISE EXCEPTION 'Source Paddy Silo does not have enough quantity';
    END IF;

    UPDATE public.storage_places
    SET quantity = quantity - v_source.quantity, activity_status = 'holding'
    WHERE id = v_source.source_paddy_silo_id;

    INSERT INTO public.storage_activity_events (
      physical_place_id, event_type, workflow_type, workflow_id,
      quantity, unit, source_place_id, destination_place_id, event_at, metadata, created_by
    ) VALUES (
      v_source.source_paddy_silo_id, 'unloaded', 'cooker_load', p_cooker_operation_id,
      v_source.quantity, 'ton', v_source.source_paddy_silo_id, v_operation.cooker_id,
      v_event_at, jsonb_build_object(
        'process', v_operation.process,
        'variety', v_operation.source_variety
      ), auth.uid()
    );
  END LOOP;

  UPDATE public.storage_places
  SET quantity = quantity + v_operation.quantity, activity_status = 'holding'
  WHERE id = v_operation.cooker_id;

  UPDATE public.cooker_operations
  SET transfer_completed_at = v_event_at, updated_at = v_event_at
  WHERE id = p_cooker_operation_id;

  INSERT INTO public.storage_activity_events (
    physical_place_id, event_type, workflow_type, workflow_id,
    quantity, unit, source_place_id, destination_place_id, event_at, metadata, created_by
  ) VALUES (
    v_operation.cooker_id, 'loaded', 'cooker_load', p_cooker_operation_id,
    v_operation.quantity, 'ton', NULL, v_operation.cooker_id, v_event_at,
    jsonb_build_object(
      'process', v_operation.process,
      'variety', v_operation.source_variety
    ), auth.uid()
  );
  RETURN true;
END;
$function$;

CREATE OR REPLACE FUNCTION public.complete_clean_cooker_transfer_base(p_holding_entry_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_holding record;
  v_plant_batch record;
  v_allocation record;
  v_source_quantity numeric;
  v_total_quantity numeric := 0;
  v_event_at timestamptz := now();
  v_net numeric;
BEGIN
  IF NOT public.is_staff(auth.uid()) THEN
    RAISE EXCEPTION 'Only mill staff can do this';
  END IF;
  SELECT holding.* INTO v_holding
  FROM public.cooker_holding_entries AS holding
  WHERE holding.id = p_holding_entry_id
    AND holding.status = 'open'
    AND holding.transferred_at IS NULL
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Cooker holding entry not found or already completed';
  END IF;

  PERFORM 1 FROM public.storage_places
  WHERE id = v_holding.cooker_id AND type IN ('cooker', 'boiler')
  FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Cooker not found'; END IF;

  SELECT pb.* INTO v_plant_batch FROM public.plant_batches AS pb WHERE pb.id = v_holding.plant_batch_id;

  FOR v_allocation IN
    SELECT allocation.source_silo_id, allocation.quantity, allocation.source_issue_id
    FROM public.plant_batch_source_allocations AS allocation
    WHERE allocation.plant_batch_id = v_holding.plant_batch_id
    ORDER BY allocation.created_at, allocation.id
  LOOP
    SELECT place.quantity INTO v_source_quantity
    FROM public.storage_places AS place
    WHERE place.id = v_allocation.source_silo_id
      AND place.type IN ('paddy_silo', 'mill_paddy_silo', 'godown', 'godown_silos', 'rice_silo', 'final_rice_silo')
    FOR UPDATE;
    IF NOT FOUND OR COALESCE(v_source_quantity, 0) < v_allocation.quantity THEN
      RAISE EXCEPTION 'Source silo does not have enough quantity';
    END IF;
    UPDATE public.storage_places
    SET quantity = COALESCE(quantity, 0) - v_allocation.quantity,
        unloading_qty = GREATEST(0, COALESCE(unloading_qty, 0) - v_allocation.quantity),
        -- Another transfer still leaving (or arriving at) this silo keeps its status.
        activity_status = CASE
          WHEN activity_status = 'loading' THEN 'loading'
          WHEN activity_status = 'unloading'
            AND COALESCE(unloading_qty, 0) - v_allocation.quantity > 0.0001 THEN 'unloading'
          ELSE 'holding'
        END
    WHERE id = v_allocation.source_silo_id;
    IF EXISTS (SELECT 1 FROM public.storage_places AS place
               WHERE place.id = v_allocation.source_silo_id AND place.type IN ('godown', 'godown_silos')) THEN
      PERFORM public.take_from_godown_lots(v_allocation.source_silo_id, v_allocation.quantity);
    END IF;
    v_total_quantity := v_total_quantity + v_allocation.quantity;

    -- Movement record the Silos and Plant screens read: paddy left this silo for the cooker.
    INSERT INTO public.drying_events(
      paddy_silo_id, qty, status, created_at, unloaded_at,
      drying_session_id, plant_batch_id, process, variety, paddy_issued_for_production_id
    ) VALUES (
      v_allocation.source_silo_id, v_allocation.quantity, 'unloaded', v_event_at, v_event_at,
      v_plant_batch.drying_session_id, v_holding.plant_batch_id, v_plant_batch.process, v_plant_batch.variety,
      (SELECT issue.id FROM public.paddy_issued_for_production AS issue WHERE issue.id = v_allocation.source_issue_id)
    );

    INSERT INTO public.storage_activity_events(
      physical_place_id, event_type, workflow_type, workflow_id, quantity, unit,
      source_place_id, destination_place_id, event_at, metadata, created_by, plant_batch_id
    ) VALUES
    (
      v_allocation.source_silo_id, 'unloaded', 'cooker_load', v_holding.id,
      v_allocation.quantity, 'ton', v_allocation.source_silo_id, v_holding.cooker_id, v_event_at,
      jsonb_build_object('plant_batch_id', v_holding.plant_batch_id, 'holding_entry_id', v_holding.id,
        'process', v_plant_batch.process, 'variety', v_plant_batch.variety, 'lifecycle_version', 'clean_v1'),
      auth.uid(), v_holding.plant_batch_id
    ),
    (
      v_holding.cooker_id, 'loaded', 'cooker_load', v_holding.id,
      v_allocation.quantity, 'ton', v_allocation.source_silo_id, v_holding.cooker_id, v_event_at,
      jsonb_build_object('plant_batch_id', v_holding.plant_batch_id, 'holding_entry_id', v_holding.id,
        'process', v_plant_batch.process, 'variety', v_plant_batch.variety, 'lifecycle_version', 'clean_v1'),
      auth.uid(), v_holding.plant_batch_id
    );
  END LOOP;

  IF v_total_quantity <= 0 OR v_total_quantity <> v_holding.quantity THEN
    RAISE EXCEPTION 'Holding quantity does not match source allocations';
  END IF;

  -- What the machine holds after the deductions and additions entered on the active batch.
  v_net := public.take_transfer_adjustments('issue_to_cooker', v_holding.id, v_holding.cooker_id, v_total_quantity,
    jsonb_build_object('plant_batch_id', v_holding.plant_batch_id));

  UPDATE public.cooker_holding_entries
  SET transferred_at = v_event_at, quantity = v_net
  WHERE id = v_holding.id;

  UPDATE public.storage_places
  SET quantity = COALESCE(quantity, 0) + v_net,
      loading_qty_qtl = GREATEST(0, COALESCE(loading_qty_qtl, 0) - v_total_quantity),
      activity_status = CASE
        WHEN activity_status = 'cooking' THEN activity_status
        WHEN activity_status = 'loading'
          AND COALESCE(loading_qty_qtl, 0) - v_total_quantity > 0.0001 THEN 'loading'
        ELSE 'holding'
      END,
      loaded_at = v_event_at,
      loading_process = COALESCE(NULLIF(trim(v_plant_batch.process), ''), loading_process),
      loading_variety = COALESCE(NULLIF(trim(v_plant_batch.variety), ''), loading_variety)
  WHERE id = v_holding.cooker_id;

  RETURN true;
END;
$function$;

CREATE OR REPLACE FUNCTION public.cancel_pending_issue_to_dryer(p_drying_session_id text)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_restored_count integer := 0;
  v_deleted_events integer := 0;
  v_state record;
  v_result json;
BEGIN
  IF NOT public.is_staff(auth.uid()) THEN
    RAISE EXCEPTION 'Only mill staff can do this';
  END IF;
  -- Step 1: Restore activity states from pending tracking table
  FOR v_state IN
    SELECT storage_place_id, previous_activity_status, previous_drying_status
    FROM public.pending_issue_activity_states
    WHERE drying_session_id = p_drying_session_id
  LOOP
    UPDATE public.storage_places
    SET activity_status = v_state.previous_activity_status,
        drying_status = v_state.previous_drying_status
    WHERE id = v_state.storage_place_id;
    
    v_restored_count := v_restored_count + 1;
  END LOOP;

  -- Step 2: Delete drying_events for this session
  DELETE FROM public.drying_events
  WHERE drying_session_id = p_drying_session_id;
  
  GET DIAGNOSTICS v_deleted_events = ROW_COUNT;

  -- Step 3: Delete pending activity state tracking entries
  DELETE FROM public.pending_issue_activity_states
  WHERE drying_session_id = p_drying_session_id;

  -- Return success result
  v_result := json_build_object(
    'success', true,
    'drying_session_id', p_drying_session_id,
    'activity_states_restored', v_restored_count,
    'events_deleted', v_deleted_events
  );

  RETURN v_result;

EXCEPTION WHEN OTHERS THEN
  -- If any step fails, the entire transaction is rolled back (atomicity)
  v_result := json_build_object(
    'success', false,
    'error', SQLERRM,
    'error_code', SQLSTATE
  );
  RETURN v_result;
END;
$function$;

CREATE OR REPLACE FUNCTION public.cancel_unload_batch(p_active_batch_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_active_batch record;
  v_destination record;
BEGIN
  IF NOT public.is_staff(auth.uid()) THEN
    RAISE EXCEPTION 'Not allowed';
  END IF;

  SELECT * INTO v_active_batch
  FROM public.active_unload_batches
  WHERE id = p_active_batch_id AND status = 'transfer_pending'
  FOR UPDATE;
  IF v_active_batch.id IS NULL THEN
    RAISE EXCEPTION 'Active unload batch not found or already completed';
  END IF;

  FOR v_destination IN
    SELECT target_silo_id, quantity, lot_number
    FROM public.active_unload_destinations
    WHERE active_unload_batch_id = p_active_batch_id
  LOOP
    UPDATE public.storage_places
    SET loading_qty_qtl = GREATEST(0, COALESCE(loading_qty_qtl, 0) - v_destination.quantity),
        activity_status = CASE
          WHEN COALESCE(loading_qty_qtl, 0) - v_destination.quantity > 0.0001 THEN activity_status
          WHEN COALESCE(unloading_qty, 0) > 0.0001 THEN 'unloading'
          WHEN type = 'dryer' AND dryer_operating_status = 'running' THEN activity_status
          ELSE 'holding' END
    WHERE id = v_destination.target_silo_id;
    -- The godown details saved for this unload go with it.
    DELETE FROM public.godown_arrival_plans AS plan
    WHERE plan.godown_id = v_destination.target_silo_id
      AND plan.source = 'Dryer unload'
      AND plan.lot_number IS NOT DISTINCT FROM v_destination.lot_number
      AND abs(plan.quantity - v_destination.quantity) < 0.0005;
    PERFORM public.release_storage_location_lock(v_destination.target_silo_id, 'dryer_unload', p_active_batch_id::text);
  END LOOP;
  PERFORM public.release_storage_location_lock(v_active_batch.dryer_id, 'dryer_unload', p_active_batch_id::text);

  UPDATE public.storage_places
  SET unloading_qty = GREATEST(0, COALESCE(unloading_qty, 0) - v_active_batch.unload_quantity),
      activity_status = CASE
        WHEN COALESCE(unloading_qty, 0) - v_active_batch.unload_quantity > 0.0001 THEN 'unloading'
        WHEN COALESCE(loading_qty_qtl, 0) > 0.0001 THEN 'loading'
        ELSE 'holding'
      END,
      drying_status = CASE
        WHEN COALESCE(unloading_qty, 0) - v_active_batch.unload_quantity > 0.0001 THEN 'unloading'
        ELSE 'holding'
      END
  WHERE id = v_active_batch.dryer_id;

  -- Deductions and additions typed for this unload were never applied.
  DELETE FROM public.transfer_adjustments
  WHERE workflow_type = 'dryer_unload' AND workflow_id = p_active_batch_id AND status = 'draft';

  UPDATE public.dried_plant_batches
  SET transfer_pending_at = NULL, updated_at = now()
  WHERE id = v_active_batch.dried_plant_batch_id;

  DELETE FROM public.active_unload_destinations WHERE active_unload_batch_id = p_active_batch_id;
  DELETE FROM public.active_unload_batches WHERE id = p_active_batch_id;
  RETURN true;
END;
$function$;


-- An issue to a dryer, cooker or boiler that is still waiting for Transfer Complete has moved
-- no stock: calling it off frees the source silos and the machine and removes the waiting batch.
CREATE OR REPLACE FUNCTION public.cancel_issue_holding(p_holding_entry_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_machine_id uuid;
  v_plant_batch_id uuid;
  v_quantity numeric;
  v_workflow text;
  v_adjustment text;
  v_source record;
BEGIN
  IF NOT public.is_staff(auth.uid()) THEN
    RAISE EXCEPTION 'Only mill staff can cancel an issue';
  END IF;

  SELECT holding.cooker_id, holding.plant_batch_id, holding.quantity
  INTO v_machine_id, v_plant_batch_id, v_quantity
  FROM public.cooker_holding_entries AS holding
  WHERE holding.id = p_holding_entry_id AND holding.status = 'open' AND holding.transferred_at IS NULL
  FOR UPDATE;
  IF FOUND THEN
    v_workflow := 'cooker_load';
    v_adjustment := 'issue_to_cooker';
  ELSE
    SELECT holding.dryer_id, holding.plant_batch_id, holding.quantity
    INTO v_machine_id, v_plant_batch_id, v_quantity
    FROM public.dryer_holding_entries AS holding
    WHERE holding.id = p_holding_entry_id AND holding.status = 'open' AND holding.transferred_at IS NULL
    FOR UPDATE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'This issue is not waiting for Transfer Complete any more';
    END IF;
    v_workflow := 'issue_to_dryer';
    v_adjustment := 'issue_to_dryer';
  END IF;

  -- The machine stops waiting for this load; another load still on its way keeps it "Loading".
  UPDATE public.storage_places
  SET loading_qty_qtl = GREATEST(0, COALESCE(loading_qty_qtl, 0) - v_quantity),
      activity_status = CASE
        WHEN lower(trim(COALESCE(activity_status, ''))) = 'loading'
          AND COALESCE(loading_qty_qtl, 0) - v_quantity <= 0.0001
          THEN CASE WHEN COALESCE(unloading_qty, 0) > 0.0001 THEN 'unloading' ELSE 'holding' END
        ELSE activity_status
      END
  WHERE id = v_machine_id;

  -- Each source silo stops "Unloading" unless another transfer is still leaving it.
  FOR v_source IN
    SELECT allocation.source_silo_id, SUM(allocation.quantity) AS quantity
    FROM public.plant_batch_source_allocations AS allocation
    WHERE allocation.plant_batch_id = v_plant_batch_id
    GROUP BY allocation.source_silo_id
    ORDER BY allocation.source_silo_id
  LOOP
    UPDATE public.storage_places
    SET unloading_qty = GREATEST(0, COALESCE(unloading_qty, 0) - v_source.quantity),
        activity_status = CASE
          WHEN lower(trim(COALESCE(activity_status, ''))) = 'unloading'
            AND COALESCE(unloading_qty, 0) - v_source.quantity <= 0.0001
            THEN CASE WHEN COALESCE(loading_qty_qtl, 0) > 0.0001 THEN 'loading' ELSE 'holding' END
          ELSE activity_status
        END
    WHERE id = v_source.source_silo_id;
  END LOOP;

  -- Deductions and additions typed for this issue were never applied.
  DELETE FROM public.transfer_adjustments
  WHERE workflow_type = v_adjustment AND workflow_id = p_holding_entry_id AND status = 'draft';

  -- The "started" entries of this issue leave the movement record with it.
  DELETE FROM public.storage_activity_events
  WHERE workflow_type = v_workflow
    AND workflow_id::text = p_holding_entry_id::text
    AND event_type IN ('loading_started', 'unloading_started');

  -- Analysis taken while the load was waiting belongs to a batch that no longer exists.
  DELETE FROM public.analysis_records WHERE plant_batch_id = v_plant_batch_id;
  DELETE FROM public.cooker_analysis_records WHERE pending_load_key = 'plant-batch:' || v_plant_batch_id::text;

  DELETE FROM public.dryer_source_allocations WHERE plant_batch_id = v_plant_batch_id;
  DELETE FROM public.plant_batch_source_allocations WHERE plant_batch_id = v_plant_batch_id;
  DELETE FROM public.cooker_holding_entries WHERE id = p_holding_entry_id;
  DELETE FROM public.dryer_holding_entries WHERE id = p_holding_entry_id;
  DELETE FROM public.plant_batches WHERE id = v_plant_batch_id;
  RETURN true;
END;
$function$;

REVOKE ALL ON FUNCTION public.cancel_issue_holding(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.cancel_issue_holding(uuid) TO authenticated, service_role;

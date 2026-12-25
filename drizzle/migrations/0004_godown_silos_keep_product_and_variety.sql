-- A godown silo keeps grain by lot, product and variety, the same as a godown.
CREATE OR REPLACE FUNCTION public.plan_godown_arrival(p_godown_id uuid, p_lot_number text, p_product product_type, p_variety text, p_quantity numeric DEFAULT 0, p_paddy_batch_id uuid DEFAULT NULL::uuid, p_source text DEFAULT ''::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_lot text := NULLIF(trim(COALESCE(p_lot_number, '')), '');
BEGIN
  IF NOT public.is_staff(auth.uid()) THEN
    RAISE EXCEPTION 'Only staff can plan a godown arrival';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.storage_places WHERE id = p_godown_id AND type IN ('godown', 'godown_silos')) THEN
    RAISE EXCEPTION 'This place is not a godown';
  END IF;
  IF v_lot IS NULL THEN
    RAISE EXCEPTION 'Enter the lot number for the godown';
  END IF;
  IF p_product IS NULL THEN
    RAISE EXCEPTION 'Choose the product going into the godown';
  END IF;
  -- Plans nobody completed, and an earlier plan for the very same arrival, are dropped.
  DELETE FROM public.godown_arrival_plans
  WHERE created_at < clock_timestamp() - interval '2 days'
     OR (godown_id = p_godown_id AND lot_number = v_lot AND product = p_product
         AND created_by IS NOT DISTINCT FROM auth.uid()
         AND paddy_batch_id IS NOT DISTINCT FROM p_paddy_batch_id
         AND abs(quantity - COALESCE(p_quantity, 0)) < 0.0005);
  INSERT INTO public.godown_arrival_plans (godown_id, lot_number, product, variety, quantity, paddy_batch_id, source, created_by)
  VALUES (p_godown_id, v_lot, p_product, NULLIF(trim(COALESCE(p_variety, '')), ''), COALESCE(p_quantity, 0),
    p_paddy_batch_id, left(COALESCE(p_source, ''), 80), auth.uid());
END;
$function$;

CREATE OR REPLACE FUNCTION public.apply_godown_arrival_plan()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_plan public.godown_arrival_plans%ROWTYPE;
  v_batch public.godown_batches%ROWTYPE;
  v_number text;
BEGIN
  IF COALESCE(NEW.quantity_qtl, 0) <= 0.0001 THEN
    RETURN NEW;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.storage_places WHERE id = NEW.godown_id AND type IN ('godown', 'godown_silos')) THEN
    RETURN NEW;
  END IF;
  SELECT * INTO v_plan
  FROM public.godown_arrival_plans
  WHERE godown_id = NEW.godown_id
  ORDER BY abs(quantity - NEW.quantity_qtl), created_at
  LIMIT 1
  FOR UPDATE;
  IF NOT FOUND THEN
    -- The rest of a movement whose first part already took the plan in this same step.
    SELECT * INTO v_batch
    FROM public.godown_batches
    WHERE godown_id = NEW.godown_id AND created_at = now()
    ORDER BY batch_number DESC
    LIMIT 1;
    IF FOUND THEN
      NEW.lot_number := v_batch.lot_number;
      NEW.product := v_batch.product;
      NEW.variety := v_batch.variety;
      UPDATE public.godown_batches SET quantity = quantity + NEW.quantity_qtl WHERE id = v_batch.id;
    END IF;
    RETURN NEW;
  END IF;
  DELETE FROM public.godown_arrival_plans WHERE id = v_plan.id;

  NEW.lot_number := v_plan.lot_number;
  NEW.product := v_plan.product;
  NEW.variety := v_plan.variety;

  IF v_plan.product = 'paddy' AND v_plan.paddy_batch_id IS NOT NULL THEN
    SELECT batch_number INTO v_number FROM public.paddy_batches WHERE id = v_plan.paddy_batch_id;
  END IF;
  IF v_number IS NULL THEN
    v_plan.paddy_batch_id := NULL;
    v_number := public.next_godown_batch_number(v_plan.product);
  END IF;
  INSERT INTO public.godown_batches (
    batch_number, product, godown_id, lot_number, variety, quantity, source, paddy_batch_id, created_by
  ) VALUES (
    v_number, v_plan.product, NEW.godown_id, v_plan.lot_number, v_plan.variety, NEW.quantity_qtl,
    v_plan.source, v_plan.paddy_batch_id, COALESCE(auth.uid(), v_plan.created_by)
  );
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.complete_unload_cooker(p_cooker_operation_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_operation public.cooker_operations;
  v_unload public.cooker_unload_batches;
  v_dest record;
  v_event_at timestamptz := now();
  v_total numeric;
  v_remaining numeric;
  v_process_done text;
  v_variety text;
  v_net numeric;
  v_place public.storage_places;
BEGIN
  IF NOT public.is_staff(auth.uid()) THEN
    RAISE EXCEPTION 'Only mill staff can complete a cooker unload';
  END IF;
  SELECT * INTO v_operation
  FROM public.cooker_operations
  WHERE id = p_cooker_operation_id
  FOR UPDATE;
  IF NOT FOUND OR v_operation.status <> 'unloading' THEN
    RAISE EXCEPTION 'Cooker operation is not unloading';
  END IF;

  SELECT * INTO v_unload
  FROM public.cooker_unload_batches
  WHERE cooker_operation_id = p_cooker_operation_id
    AND status = 'transfer_pending'
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Cooker unload batch not found';
  END IF;

  SELECT COALESCE(SUM(quantity), 0) INTO v_total
  FROM public.cooker_unload_destinations
  WHERE cooker_unload_batch_id = v_unload.id;

  v_process_done := public.format_process_done(v_unload.cooked_plant_batch_id, v_operation.process_done);
  v_variety := NULLIF(NULLIF(NULLIF(trim(COALESCE(v_operation.source_variety, '')), ''), 'Mixed'), 'Unknown');

  FOR v_dest IN
    SELECT *
    FROM public.cooker_unload_destinations
    WHERE cooker_unload_batch_id = v_unload.id
    FOR UPDATE
  LOOP
    -- What arrives after the deductions and additions entered on the active batch.
    v_net := public.take_transfer_adjustments('cooker_unload', v_unload.id, v_dest.target_silo_id, v_dest.quantity,
      jsonb_build_object('source_place_id', v_operation.cooker_id, 'cooker_operation_id', p_cooker_operation_id,
        'cooked_plant_batch_id', v_unload.cooked_plant_batch_id));
    -- Room is checked on what arrives, after the deductions and additions.
    SELECT * INTO v_place FROM public.storage_places WHERE id = v_dest.target_silo_id FOR UPDATE;
    IF v_place.capacity IS NOT NULL AND COALESCE(v_place.quantity, 0) + v_net > v_place.capacity + 0.0001 THEN
      RAISE EXCEPTION '% does not have enough room left for % ton', v_place.name, v_net;
    END IF;
    UPDATE public.storage_places
    SET quantity = COALESCE(quantity, 0) + v_net,
        -- Another load still on its way in keeps the place "Loading".
        activity_status = CASE
          WHEN COALESCE(loading_qty_qtl, 0) - v_dest.quantity > 0.0001 THEN activity_status
          WHEN COALESCE(unloading_qty, 0) > 0.0001 THEN 'unloading'
          WHEN type = 'dryer' AND dryer_operating_status = 'running' THEN activity_status
          ELSE 'holding'
        END,
        loading_qty_qtl = GREATEST(0, COALESCE(loading_qty_qtl, 0) - v_dest.quantity),
        loaded_at = v_event_at,
        loading_process = COALESCE(v_operation.process, loading_process),
        loading_variety = COALESCE(v_variety, loading_variety)
    WHERE id = v_dest.target_silo_id;

    -- A godown keeps its grain by lot: the lot, product and variety come from the arrival plan.
    IF EXISTS (SELECT 1 FROM public.storage_places AS place WHERE place.id = v_dest.target_silo_id AND place.type IN ('godown', 'godown_silos')) THEN
      INSERT INTO public.godown_lot_inventory (godown_id, lot_number, quantity_qtl)
      VALUES (v_dest.target_silo_id, '—', v_net)
      ON CONFLICT (godown_id, lot_number) DO UPDATE
      SET quantity_qtl = godown_lot_inventory.quantity_qtl + EXCLUDED.quantity_qtl, updated_at = now();
    END IF;

    INSERT INTO public.storage_activity_events(
      physical_place_id, event_type, workflow_type, workflow_id,
      quantity, unit, source_place_id, destination_place_id, event_at,
      metadata, created_by, processing_load_id, output_batch_id
    ) VALUES (
      v_dest.target_silo_id, 'loaded', 'cooker_unload', p_cooker_operation_id,
      v_net, 'ton', v_operation.cooker_id, v_dest.target_silo_id,
      v_event_at,
      jsonb_build_object(
        'process', v_operation.process,
        'variety', v_variety,
        'process_done', v_process_done,
        'cooked_plant_batch_id', v_unload.cooked_plant_batch_id
      ),
      auth.uid(), p_cooker_operation_id, v_unload.cooked_plant_batch_id
    );

    -- Into a dryer, another cooker or a boiler: it arrives as a load that machine can start.
    PERFORM public.receive_into_machine(
      v_dest.target_silo_id, v_net, v_operation.cooker_id, 'cooked_plant_batch',
      v_unload.cooked_plant_batch_id, v_event_at
    );
  END LOOP;

  UPDATE public.cooked_plant_batches
  SET unloaded_quantity = COALESCE(unloaded_quantity, 0) + v_total,
      remaining_quantity = GREATEST(0, remaining_quantity - v_total),
      status = CASE WHEN remaining_quantity - v_total <= 0 THEN 'unloaded' ELSE 'active' END,
      updated_at = v_event_at
  WHERE id = v_unload.cooked_plant_batch_id
  RETURNING remaining_quantity INTO v_remaining;

  UPDATE public.cooker_plant_batches
  SET remaining_quantity = GREATEST(0, remaining_quantity - v_total),
      status = CASE WHEN COALESCE(v_remaining, 0) <= 0 THEN 'unloaded' ELSE 'completed' END,
      updated_at = v_event_at
  WHERE cooker_operation_id = p_cooker_operation_id;

  UPDATE public.storage_places
  SET quantity = GREATEST(0, COALESCE(quantity, 0) - v_total),
      activity_status = CASE
        WHEN COALESCE(unloading_qty, 0) - v_total > 0.0001 THEN 'unloading'
        WHEN COALESCE(loading_qty_qtl, 0) > 0.0001 THEN 'loading'
        ELSE 'holding' END,
      unloading_qty = GREATEST(0, COALESCE(unloading_qty, 0) - v_total),
      loading_process = CASE WHEN COALESCE(quantity, 0) - v_total <= 0 THEN NULL ELSE loading_process END,
      loading_variety = CASE WHEN COALESCE(quantity, 0) - v_total <= 0 THEN NULL ELSE loading_variety END
  WHERE id = v_operation.cooker_id;

  -- The cooker's own card moves on from "Unloading" once the transfer is done.
  INSERT INTO public.storage_activity_events(
    physical_place_id, event_type, workflow_type, workflow_id,
    quantity, unit, source_place_id, event_at,
    metadata, created_by, processing_load_id, output_batch_id
  ) VALUES (
    v_operation.cooker_id, 'unloaded', 'cooker_unload', p_cooker_operation_id,
    v_total, 'ton', v_operation.cooker_id, v_event_at,
    jsonb_build_object(
      'process', v_operation.process,
      'variety', v_variety,
      'process_done', v_process_done,
      'cooked_plant_batch_id', v_unload.cooked_plant_batch_id
    ),
    auth.uid(), p_cooker_operation_id, v_unload.cooked_plant_batch_id
  );

  -- Completing the unload releases the silos, then the arrivals are written to the movement record.
  UPDATE public.cooker_unload_batches
  SET status = 'completed', completed_at = v_event_at
  WHERE id = v_unload.id;

  INSERT INTO public.drying_events(
    unload_silo_id, qty, status, created_at, unloaded_at,
    process, variety, process_done, plant_batch_id, cooked_plant_batch_id
  )
  SELECT destination.target_silo_id, destination.quantity + COALESCE((
      SELECT SUM(CASE WHEN adjustment.direction = 'add' THEN adjustment.quantity ELSE -adjustment.quantity END)
      FROM public.transfer_adjustments AS adjustment
      WHERE adjustment.workflow_type = 'cooker_unload' AND adjustment.workflow_id = v_unload.id
        AND adjustment.destination_place_id = destination.target_silo_id AND adjustment.status = 'applied'), 0),
    'unloaded', v_event_at, v_event_at,
    v_operation.process, v_variety, v_process_done, v_operation.plant_batch_id, v_unload.cooked_plant_batch_id
  FROM public.cooker_unload_destinations AS destination
  WHERE destination.cooker_unload_batch_id = v_unload.id AND destination.quantity > 0;

  UPDATE public.cooker_operations
  SET status = CASE WHEN COALESCE(v_remaining, 0) <= 0 THEN 'unloaded' ELSE 'completed' END,
      unload_completed_at = v_event_at,
      updated_at = v_event_at
  WHERE id = p_cooker_operation_id;

  RETURN true;
END;
$function$;

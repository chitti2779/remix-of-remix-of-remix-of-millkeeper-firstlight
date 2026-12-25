-- What issues still waiting for Transfer Complete will take from a place.
CREATE OR REPLACE FUNCTION public.storage_place_reserved(p_place_id uuid)
 RETURNS numeric
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  SELECT COALESCE(SUM(allocation.quantity), 0)
  FROM public.plant_batch_source_allocations AS allocation
  WHERE allocation.source_silo_id = p_place_id
    AND (EXISTS (SELECT 1 FROM public.dryer_holding_entries AS holding
                 WHERE holding.plant_batch_id = allocation.plant_batch_id
                   AND holding.status = 'open' AND holding.transferred_at IS NULL)
      OR EXISTS (SELECT 1 FROM public.cooker_holding_entries AS holding
                 WHERE holding.plant_batch_id = allocation.plant_batch_id
                   AND holding.status = 'open' AND holding.transferred_at IS NULL));
$function$;
REVOKE ALL ON FUNCTION public.storage_place_reserved(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.storage_place_reserved(uuid) TO authenticated, service_role;

CREATE OR REPLACE FUNCTION public.move_stock_between_storage(p_source_id uuid, p_destination_id uuid, p_lots jsonb, p_remarks text DEFAULT NULL::text, p_adjustments jsonb DEFAULT NULL::jsonb)
 RETURNS numeric
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_kinds text[] := ARRAY['paddy_silo', 'mill_paddy_silo', 'godown', 'godown_silos', 'rice_silo', 'final_rice_silo'];
  v_source public.storage_places;
  v_destination public.storage_places;
  v_source_qty numeric;
  v_lot jsonb;
  v_qty numeric;
  v_total numeric := 0;
  v_event_at timestamptz := now();
  v_event_id uuid;
  v_delta numeric := 0;
  v_net numeric;
  v_arrived numeric;
  v_first jsonb;
  v_reserved numeric;
  v_sent_sum numeric := 0;
  v_arrived_sum numeric := 0;
  v_room numeric;
BEGIN
  IF NOT public.is_staff(auth.uid()) THEN
    RAISE EXCEPTION 'Only mill staff can move stock';
  END IF;
  IF p_source_id IS NULL OR p_destination_id IS NULL OR p_source_id = p_destination_id THEN
    RAISE EXCEPTION 'Choose two different containers';
  END IF;
  IF jsonb_typeof(p_lots) IS DISTINCT FROM 'array' OR jsonb_array_length(p_lots) = 0 THEN
    RAISE EXCEPTION 'Nothing to move';
  END IF;

  PERFORM 1 FROM public.storage_places
  WHERE id IN (p_source_id, p_destination_id)
  ORDER BY id
  FOR UPDATE;
  SELECT * INTO v_source FROM public.storage_places WHERE id = p_source_id;
  SELECT * INTO v_destination FROM public.storage_places WHERE id = p_destination_id;
  IF v_source.id IS NULL OR NOT (v_source.type = ANY (v_kinds)) THEN
    RAISE EXCEPTION 'This container cannot be moved out of directly';
  END IF;
  IF v_destination.id IS NULL OR NOT (v_destination.type = ANY (v_kinds)) THEN
    RAISE EXCEPTION 'This container cannot be moved into directly';
  END IF;
  PERFORM public.assert_storage_locations_available(ARRAY[p_source_id, p_destination_id]);

  SELECT COALESCE(SUM(COALESCE(NULLIF(lot->>'quantity', '')::numeric, 0)), 0)
  INTO v_total
  FROM jsonb_array_elements(p_lots) AS lot;
  IF v_total <= 0 THEN
    RAISE EXCEPTION 'Quantity must be greater than zero';
  END IF;

  v_source_qty := COALESCE(v_source.quantity, (
    SELECT SUM(lot.quantity_qtl) FROM public.godown_lot_inventory AS lot WHERE lot.godown_id = p_source_id
  ), 0);
  IF v_total > v_source_qty + 0.0001 THEN
    RAISE EXCEPTION 'Only % is in % to move', v_source_qty, v_source.name;
  END IF;
  -- Grain already issued to a machine and waiting for Transfer Complete is not free to move.
  v_reserved := public.storage_place_reserved(p_source_id);
  IF v_total > v_source_qty - v_reserved + 0.0001 THEN
    RAISE EXCEPTION 'Only % ton is free to move from %; the rest is waiting for Transfer Complete',
      round(GREATEST(0, v_source_qty - v_reserved), 3), v_source.name;
  END IF;
  -- Deductions and additions entered for this move: the source gives up what was sent, the
  -- destination receives what is left after them.
  IF jsonb_typeof(p_adjustments) = 'array' THEN
    SELECT COALESCE(SUM(CASE WHEN entry->>'direction' = 'add' THEN 1 ELSE -1 END
      * GREATEST(COALESCE(NULLIF(entry->>'quantity', '')::numeric, 0), 0)), 0)
    INTO v_delta FROM jsonb_array_elements(p_adjustments) AS entry;
  END IF;
  v_net := round(v_total + v_delta, 3);
  IF v_net <= 0 THEN
    RAISE EXCEPTION 'The deductions cannot take away everything that was moved';
  END IF;
  -- Room left counts loads already on their way in, the same as the screen shows.
  v_room := v_destination.capacity - COALESCE(v_destination.quantity, 0) - COALESCE(v_destination.loading_qty_qtl, 0);
  IF v_destination.capacity IS NOT NULL AND v_net > v_room + 0.0001 THEN
    RAISE EXCEPTION '% has room for only % ton', v_destination.name, round(GREATEST(0, v_room), 3);
  END IF;

  FOR v_lot IN SELECT value FROM jsonb_array_elements(p_lots)
  LOOP
    v_qty := COALESCE(NULLIF(v_lot->>'quantity', '')::numeric, 0);
    CONTINUE WHEN v_qty <= 0;

    v_first := COALESCE(v_first, v_lot);
    v_arrived := v_qty;
    v_sent_sum := v_sent_sum + v_qty;
    IF v_delta = 0 THEN
      -- Movement record the Silos and Plant screens read: left the source, arrived in the destination.
      INSERT INTO public.drying_events(
        paddy_silo_id, unload_silo_id, qty, status, created_at, unloaded_at,
        process, variety, process_done, issued_group_key,
        plant_batch_id, dried_plant_batch_id, cooked_plant_batch_id, paddy_issued_for_production_id,
        rice_stage
      ) VALUES (
        p_source_id, p_destination_id, v_qty, 'unloaded', v_event_at, v_event_at,
        NULLIF(trim(COALESCE(v_lot->>'process', '')), ''),
        NULLIF(trim(COALESCE(v_lot->>'variety', '')), ''),
        NULLIF(trim(COALESCE(v_lot->>'process_done', '')), ''),
        NULLIF(trim(COALESCE(v_lot->>'batch_name', '')), ''),
        NULLIF(v_lot->>'plant_batch_id', '')::uuid,
        NULLIF(v_lot->>'dried_plant_batch_id', '')::uuid,
        NULLIF(v_lot->>'cooked_plant_batch_id', '')::uuid,
        (SELECT issue.id FROM public.paddy_issued_for_production AS issue
          WHERE issue.id = NULLIF(v_lot->>'paddy_issued_for_production_id', '')::uuid),
        CASE WHEN v_lot->>'rice_stage' IN ('finished', 'unpolished') THEN v_lot->>'rice_stage' END
      )
      RETURNING id INTO v_event_id;

    ELSE
      -- With a deduction or addition the two sides differ: one record for what left, one for what arrived.
      -- Each lot takes its share; the last one takes what is left, so the lots add up
      -- to exactly what the destination receives.
      IF v_sent_sum >= v_total - 0.0000001 THEN
        v_arrived := GREATEST(0, v_net - v_arrived_sum);
      ELSE
        v_arrived := LEAST(round(v_qty * v_net / v_total, 3), GREATEST(0, v_net - v_arrived_sum));
      END IF;
      v_arrived_sum := v_arrived_sum + v_arrived;
      INSERT INTO public.drying_events(
        paddy_silo_id, unload_silo_id, qty, status, created_at, unloaded_at,
        process, variety, process_done, issued_group_key,
        plant_batch_id, dried_plant_batch_id, cooked_plant_batch_id, paddy_issued_for_production_id,
        rice_stage
      ) VALUES (
        p_source_id, NULL, v_qty, 'unloaded', v_event_at, v_event_at,
        NULLIF(trim(COALESCE(v_lot->>'process', '')), ''),
        NULLIF(trim(COALESCE(v_lot->>'variety', '')), ''),
        NULLIF(trim(COALESCE(v_lot->>'process_done', '')), ''),
        NULLIF(trim(COALESCE(v_lot->>'batch_name', '')), ''),
        NULLIF(v_lot->>'plant_batch_id', '')::uuid,
        NULLIF(v_lot->>'dried_plant_batch_id', '')::uuid,
        NULLIF(v_lot->>'cooked_plant_batch_id', '')::uuid,
        (SELECT issue.id FROM public.paddy_issued_for_production AS issue
          WHERE issue.id = NULLIF(v_lot->>'paddy_issued_for_production_id', '')::uuid),
        CASE WHEN v_lot->>'rice_stage' IN ('finished', 'unpolished') THEN v_lot->>'rice_stage' END
      );
      INSERT INTO public.drying_events(
        paddy_silo_id, unload_silo_id, qty, status, created_at, unloaded_at,
        process, variety, process_done, issued_group_key,
        plant_batch_id, dried_plant_batch_id, cooked_plant_batch_id, paddy_issued_for_production_id,
        rice_stage
      ) VALUES (
        NULL, p_destination_id, v_arrived, 'unloaded', v_event_at, v_event_at,
        NULLIF(trim(COALESCE(v_lot->>'process', '')), ''),
        NULLIF(trim(COALESCE(v_lot->>'variety', '')), ''),
        NULLIF(trim(COALESCE(v_lot->>'process_done', '')), ''),
        NULLIF(trim(COALESCE(v_lot->>'batch_name', '')), ''),
        NULLIF(v_lot->>'plant_batch_id', '')::uuid,
        NULLIF(v_lot->>'dried_plant_batch_id', '')::uuid,
        NULLIF(v_lot->>'cooked_plant_batch_id', '')::uuid,
        (SELECT issue.id FROM public.paddy_issued_for_production AS issue
          WHERE issue.id = NULLIF(v_lot->>'paddy_issued_for_production_id', '')::uuid),
        CASE WHEN v_lot->>'rice_stage' IN ('finished', 'unpolished') THEN v_lot->>'rice_stage' END
      )
      RETURNING id INTO v_event_id;
    END IF;

    IF v_destination.type IN ('godown', 'godown_silos') THEN
      INSERT INTO public.godown_lot_inventory (godown_id, lot_number, quantity_qtl)
      VALUES (p_destination_id, COALESCE(NULLIF(trim(COALESCE(v_lot->>'lot_number', '')), ''), '—'), v_arrived)
      ON CONFLICT (godown_id, lot_number) DO UPDATE
      SET quantity_qtl = godown_lot_inventory.quantity_qtl + EXCLUDED.quantity_qtl,
          updated_at = v_event_at;
    END IF;
  END LOOP;

  IF v_source.type IN ('godown', 'godown_silos') THEN
    PERFORM public.take_from_godown_lots(p_source_id, v_total);
  END IF;

  UPDATE public.storage_places
  SET quantity = GREATEST(0, v_source_qty - v_total),
      loading_process = CASE WHEN v_source_qty - v_total <= 0.0001 THEN NULL ELSE loading_process END,
      loading_variety = CASE WHEN v_source_qty - v_total <= 0.0001 THEN NULL ELSE loading_variety END,
      remarks = COALESCE(NULLIF(trim(COALESCE(p_remarks, '')), ''), remarks)
  WHERE id = p_source_id;

  UPDATE public.storage_places
  SET quantity = COALESCE(quantity, 0) + v_net,
      loaded_at = v_event_at
  WHERE id = p_destination_id;

  IF v_delta <> 0 OR (jsonb_typeof(p_adjustments) = 'array' AND jsonb_array_length(p_adjustments) > 0) THEN
    INSERT INTO public.transfer_adjustments(
      workflow_type, workflow_id, destination_place_id, source_place_id, direction, reason, quantity,
      base_quantity, received_quantity, status, applied_at, created_by,
      plant_batch_id, dried_plant_batch_id, cooked_plant_batch_id, paddy_issued_for_production_id
    )
    SELECT 'storage_transfer', v_event_id, p_destination_id, p_source_id,
      CASE WHEN entry->>'direction' = 'add' THEN 'add' ELSE 'deduct' END,
      COALESCE(NULLIF(trim(COALESCE(entry->>'reason', '')), ''), 'Other'),
      round(NULLIF(entry->>'quantity', '')::numeric, 3), v_total, v_net, 'applied', v_event_at, auth.uid(),
      NULLIF(v_first->>'plant_batch_id', '')::uuid, NULLIF(v_first->>'dried_plant_batch_id', '')::uuid,
      NULLIF(v_first->>'cooked_plant_batch_id', '')::uuid, NULLIF(v_first->>'paddy_issued_for_production_id', '')::uuid
    FROM jsonb_array_elements(p_adjustments) AS entry
    WHERE COALESCE(NULLIF(entry->>'quantity', '')::numeric, 0) > 0;
  END IF;

  INSERT INTO public.storage_activity_events(
    physical_place_id, event_type, workflow_type, workflow_id, quantity, unit,
    source_place_id, destination_place_id, event_at, metadata, created_by
  ) VALUES
  (p_source_id, 'unloaded', 'storage_transfer', v_event_id, v_total, 'ton',
    p_source_id, p_destination_id, v_event_at,
    jsonb_strip_nulls(jsonb_build_object('remarks', NULLIF(trim(COALESCE(p_remarks, '')), ''))), auth.uid()),
  (p_destination_id, 'loaded', 'storage_transfer', v_event_id, v_net, 'ton',
    p_source_id, p_destination_id, v_event_at,
    jsonb_strip_nulls(jsonb_build_object('remarks', NULLIF(trim(COALESCE(p_remarks, '')), ''))), auth.uid());

  RETURN v_total;
END;
$function$;

CREATE OR REPLACE FUNCTION public.create_clean_issue_holding(p_equipment_type text, p_equipment_id uuid, p_allocations jsonb, p_process_done text DEFAULT NULL::text, p_dryer_source_allocations jsonb DEFAULT NULL::jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_issue_id uuid := gen_random_uuid();
  v_plant_batch_id uuid := gen_random_uuid();
  v_equipment_type text := lower(trim(p_equipment_type));
  -- A boiler is handled like a cooker; only the place type differs.
  v_place_type text := lower(trim(p_equipment_type));
  v_allocation jsonb;
  v_source_silo_id uuid;
  v_source_batch_id uuid;
  v_source_issue_id uuid;
  v_source_batch_type text;
  v_quantity numeric;
  v_total_quantity numeric := 0;
  v_first_process text;
  v_first_source_batch_id uuid;
  v_first_source_batch_type text;
  v_first_source_issue_id uuid;
  v_holding_id uuid;
  v_process text;
  v_variety text;
  v_event_at timestamptz := now();
  v_source record;
  v_source_ids uuid[];
  v_workflow text;
  v_machine public.storage_places;
  v_room numeric;
BEGIN
  IF NOT public.is_staff(auth.uid()) THEN
    RAISE EXCEPTION 'Only mill staff can issue grain';
  END IF;
  IF v_equipment_type = 'boiler' THEN
    v_equipment_type := 'cooker';
  END IF;
  IF v_equipment_type NOT IN ('cooker', 'dryer') THEN
    RAISE EXCEPTION 'Unsupported holding equipment type';
  END IF;
  IF p_equipment_id IS NULL THEN
    RAISE EXCEPTION 'Holding equipment is required';
  END IF;
  IF jsonb_typeof(p_allocations) <> 'array' OR jsonb_array_length(p_allocations) = 0 THEN
    RAISE EXCEPTION 'At least one source allocation is required';
  END IF;
  IF v_equipment_type = 'cooker' AND p_process_done NOT IN ('steam', 'boiled') THEN
    RAISE EXCEPTION 'Cooker Process Done must be steam or boiled';
  END IF;

  -- Every place this issue touches is locked in one fixed order, so two issues over the
  -- same places can never wait on each other.
  PERFORM 1 FROM public.storage_places
  WHERE id = p_equipment_id
     OR id IN (SELECT COALESCE(NULLIF(item.value->>'source_paddy_silo_id', '')::uuid,
                               NULLIF(item.value->>'source_silo_id', '')::uuid)
               FROM jsonb_array_elements(p_allocations) AS item)
  ORDER BY id
  FOR UPDATE;

  SELECT * INTO v_machine
  FROM public.storage_places
  WHERE id = p_equipment_id
    AND (type = v_place_type OR (v_equipment_type = 'cooker' AND type IN ('cooker', 'boiler')))
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Holding equipment not found';
  END IF;
  -- A place that is part of another movement still under way cannot take part in this one.
  PERFORM public.assert_storage_locations_available(ARRAY[p_equipment_id]);

  FOR v_allocation IN SELECT value FROM jsonb_array_elements(p_allocations)
  LOOP
    v_source_silo_id := NULLIF(v_allocation->>'source_paddy_silo_id', '')::uuid;
    IF v_source_silo_id IS NULL THEN
      v_source_silo_id := NULLIF(v_allocation->>'source_silo_id', '')::uuid;
    END IF;
    v_source_batch_id := COALESCE(
      NULLIF(v_allocation->>'paddy_batch_id', '')::uuid,
      NULLIF(v_allocation->>'plant_batch_id', '')::uuid,
      NULLIF(v_allocation->>'dried_plant_batch_id', '')::uuid,
      NULLIF(v_allocation->>'source_batch_id', '')::uuid
    );
    v_source_issue_id := COALESCE(
      NULLIF(v_allocation->>'paddy_issued_for_production_id', '')::uuid,
      NULLIF(v_allocation->>'source_issue_id', '')::uuid
    );
    v_source_batch_type := CASE
      WHEN NULLIF(v_allocation->>'paddy_batch_id', '') IS NOT NULL THEN 'paddy_batch'
      WHEN NULLIF(v_allocation->>'plant_batch_id', '') IS NOT NULL THEN 'plant_batch'
      WHEN NULLIF(v_allocation->>'dried_plant_batch_id', '') IS NOT NULL THEN 'dried_plant_batch'
      WHEN NULLIF(v_allocation->>'source_batch_id', '') IS NOT NULL
        THEN COALESCE(NULLIF(v_allocation->>'source_type', ''), 'source_batch')
      ELSE 'silo_allocation'
    END;
    v_quantity := COALESCE(
      NULLIF(v_allocation->>'quantity', '')::numeric,
      NULLIF(v_allocation->>'qty', '')::numeric
    );

    IF v_source_silo_id IS NULL OR COALESCE(v_quantity, 0) <= 0 THEN
      RAISE EXCEPTION 'Every source allocation requires a source silo and positive quantity';
    END IF;

    PERFORM 1
    FROM public.storage_places
    WHERE id = v_source_silo_id
      AND type IN ('paddy_silo', 'mill_paddy_silo', 'godown', 'godown_silos', 'rice_silo', 'final_rice_silo')
    FOR UPDATE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Source silo not found';
    END IF;
    PERFORM public.assert_storage_locations_available(ARRAY[v_source_silo_id]);

    IF v_first_source_batch_id IS NULL THEN
      v_first_source_batch_id := v_source_batch_id;
      v_first_source_batch_type := v_source_batch_type;
      v_first_source_issue_id := v_source_issue_id;
      v_first_process := NULLIF(v_allocation->>'process', '');
    END IF;
    v_total_quantity := v_total_quantity + v_quantity;
  END LOOP;

  -- Each source must hold what is asked of it, after what earlier issues still waiting
  -- for Transfer Complete will take from it.
  FOR v_source IN
    SELECT place.name,
      COALESCE(place.quantity, (SELECT SUM(lot.quantity_qtl) FROM public.godown_lot_inventory AS lot
                                WHERE lot.godown_id = place.id), 0) AS quantity,
      asked.quantity AS asked,
      COALESCE((
        SELECT SUM(allocation.quantity)
        FROM public.plant_batch_source_allocations AS allocation
        WHERE allocation.source_silo_id = asked.source_silo_id
          AND (EXISTS (SELECT 1 FROM public.dryer_holding_entries AS holding
                       WHERE holding.plant_batch_id = allocation.plant_batch_id
                         AND holding.status = 'open' AND holding.transferred_at IS NULL)
            OR EXISTS (SELECT 1 FROM public.cooker_holding_entries AS holding
                       WHERE holding.plant_batch_id = allocation.plant_batch_id
                         AND holding.status = 'open' AND holding.transferred_at IS NULL))
      ), 0) AS reserved
    FROM (
      SELECT COALESCE(NULLIF(item.value->>'source_paddy_silo_id', '')::uuid,
                      NULLIF(item.value->>'source_silo_id', '')::uuid) AS source_silo_id,
             SUM(COALESCE(NULLIF(item.value->>'quantity', '')::numeric,
                          NULLIF(item.value->>'qty', '')::numeric)) AS quantity
      FROM jsonb_array_elements(p_allocations) AS item
      GROUP BY 1
    ) AS asked
    JOIN public.storage_places AS place ON place.id = asked.source_silo_id
  LOOP
    IF v_source.asked > v_source.quantity - v_source.reserved + 0.0001 THEN
      RAISE EXCEPTION 'Only % ton is free to issue from %',
        round(GREATEST(0, v_source.quantity - v_source.reserved), 3), v_source.name;
    END IF;
  END LOOP;

  -- The machine must have room, counting what is already on its way in.
  IF v_machine.capacity IS NOT NULL THEN
    v_room := v_machine.capacity - COALESCE(v_machine.quantity, 0) - COALESCE(v_machine.loading_qty_qtl, 0);
    IF v_total_quantity > v_room + 0.0001 THEN
      RAISE EXCEPTION '% has room for only % ton', v_machine.name, round(GREATEST(0, v_room), 3);
    END IF;
  END IF;

  INSERT INTO public.plant_batches(
    id, drying_session_id, plant_batch_number, originating_issue_id,
    source_batch_type, source_batch_id, issued_quantity, lifecycle_version
  ) VALUES (
    v_plant_batch_id,
    'clean-issue-' || v_issue_id::text,
    nextval('public.plant_batch_seq'),
    v_first_source_issue_id,
    v_first_source_batch_type,
    v_first_source_batch_id,
    v_total_quantity,
    'clean_v1'
  );

  IF v_equipment_type = 'cooker' THEN
    INSERT INTO public.cooker_holding_entries(
      cooker_id, plant_batch_id, quantity, status, entered_at
    ) VALUES (
      p_equipment_id, v_plant_batch_id, v_total_quantity, 'open', now()
    )
    RETURNING id INTO v_holding_id;
  ELSE
    INSERT INTO public.dryer_holding_entries(
      dryer_id, plant_batch_id, quantity, status, entered_at
    ) VALUES (
      p_equipment_id, v_plant_batch_id, v_total_quantity, 'open', now()
    )
    RETURNING id INTO v_holding_id;
  END IF;

  FOR v_allocation IN SELECT value FROM jsonb_array_elements(p_allocations)
  LOOP
    v_source_silo_id := COALESCE(
      NULLIF(v_allocation->>'source_paddy_silo_id', '')::uuid,
      NULLIF(v_allocation->>'source_silo_id', '')::uuid
    );
    v_source_batch_id := COALESCE(
      NULLIF(v_allocation->>'paddy_batch_id', '')::uuid,
      NULLIF(v_allocation->>'plant_batch_id', '')::uuid,
      NULLIF(v_allocation->>'dried_plant_batch_id', '')::uuid,
      NULLIF(v_allocation->>'source_batch_id', '')::uuid
    );
    v_source_issue_id := COALESCE(
      NULLIF(v_allocation->>'paddy_issued_for_production_id', '')::uuid,
      NULLIF(v_allocation->>'source_issue_id', '')::uuid
    );
    v_source_batch_type := CASE
      WHEN NULLIF(v_allocation->>'paddy_batch_id', '') IS NOT NULL THEN 'paddy_batch'
      WHEN NULLIF(v_allocation->>'plant_batch_id', '') IS NOT NULL THEN 'plant_batch'
      WHEN NULLIF(v_allocation->>'dried_plant_batch_id', '') IS NOT NULL THEN 'dried_plant_batch'
      WHEN NULLIF(v_allocation->>'source_batch_id', '') IS NOT NULL
        THEN COALESCE(NULLIF(v_allocation->>'source_type', ''), 'source_batch')
      ELSE 'silo_allocation'
    END;
    v_quantity := COALESCE(
      NULLIF(v_allocation->>'quantity', '')::numeric,
      NULLIF(v_allocation->>'qty', '')::numeric
    );

    INSERT INTO public.plant_batch_source_allocations(
      plant_batch_id, source_silo_id, source_batch_type,
      source_batch_id, source_issue_id, quantity
    ) VALUES (
      v_plant_batch_id, v_source_silo_id, v_source_batch_type,
      v_source_batch_id, v_source_issue_id, v_quantity
    );
  END LOOP;

  -- From here until Transfer Complete the source silos read "Unloading" and the
  -- dryer or cooker reads "Loading"; the stock itself moves at Transfer Complete.
  v_workflow := CASE WHEN v_equipment_type = 'cooker' THEN 'cooker_load' ELSE 'issue_to_dryer' END;

  SELECT NULLIF(trim(pb.process), ''), NULLIF(trim(pb.variety), '')
  INTO v_process, v_variety
  FROM public.plant_batches AS pb
  WHERE pb.id = v_plant_batch_id;

  SELECT array_agg(DISTINCT allocation.source_silo_id)
  INTO v_source_ids
  FROM public.plant_batch_source_allocations AS allocation
  WHERE allocation.plant_batch_id = v_plant_batch_id;

  FOR v_source IN
    SELECT allocation.source_silo_id, SUM(allocation.quantity) AS quantity
    FROM public.plant_batch_source_allocations AS allocation
    WHERE allocation.plant_batch_id = v_plant_batch_id
    GROUP BY allocation.source_silo_id
  LOOP
    UPDATE public.storage_places
    SET activity_status = CASE
          WHEN COALESCE(NULLIF(lower(trim(activity_status)), ''), 'holding') = 'holding' THEN 'unloading'
          ELSE activity_status
        END,
        unloading_qty = COALESCE(unloading_qty, 0) + v_source.quantity
    WHERE id = v_source.source_silo_id;

    INSERT INTO public.storage_activity_events(
      physical_place_id, event_type, workflow_type, workflow_id, quantity, unit,
      source_place_id, destination_place_id, event_at, metadata, created_by, plant_batch_id
    ) VALUES (
      v_source.source_silo_id, 'unloading_started', v_workflow, v_holding_id,
      v_source.quantity, 'ton', v_source.source_silo_id, p_equipment_id, v_event_at,
      jsonb_strip_nulls(jsonb_build_object('plant_batch_id', v_plant_batch_id, 'holding_entry_id', v_holding_id,
        'process', v_process, 'variety', v_variety, 'lifecycle_version', 'clean_v1')),
      auth.uid(), v_plant_batch_id
    );
  END LOOP;

  UPDATE public.storage_places
  SET activity_status = CASE
        WHEN dryer_operating_status = 'running' THEN activity_status
        WHEN COALESCE(NULLIF(lower(trim(activity_status)), ''), 'holding') = 'holding' THEN 'loading'
        ELSE activity_status
      END,
      loading_qty_qtl = COALESCE(loading_qty_qtl, 0) + v_total_quantity
  WHERE id = p_equipment_id;

  INSERT INTO public.storage_activity_events(
    physical_place_id, event_type, workflow_type, workflow_id, quantity, unit,
    source_place_id, destination_place_id, event_at, metadata, created_by, plant_batch_id
  ) VALUES (
    p_equipment_id, 'loading_started', v_workflow, v_holding_id,
    v_total_quantity, 'ton',
    CASE WHEN array_length(v_source_ids, 1) = 1 THEN v_source_ids[1] ELSE NULL END,
    p_equipment_id, v_event_at,
    jsonb_strip_nulls(jsonb_build_object('plant_batch_id', v_plant_batch_id, 'holding_entry_id', v_holding_id,
      'process', v_process, 'variety', v_variety, 'lifecycle_version', 'clean_v1')),
    auth.uid(), v_plant_batch_id
  );

  RETURN v_plant_batch_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.complete_clean_dryer_transfer(p_holding_entry_id uuid)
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
  v_order integer := 0;
BEGIN
  IF NOT public.is_staff(auth.uid()) THEN
    RAISE EXCEPTION 'Only mill staff can do this';
  END IF;
  SELECT holding.* INTO v_holding
  FROM public.dryer_holding_entries AS holding
  WHERE holding.id = p_holding_entry_id
    AND holding.status = 'open'
    AND holding.transferred_at IS NULL
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Dryer holding entry not found or already completed';
  END IF;

  PERFORM 1 FROM public.storage_places
  WHERE id = v_holding.dryer_id AND type = 'dryer'
  FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Dryer not found'; END IF;

  SELECT pb.* INTO v_plant_batch FROM public.plant_batches AS pb WHERE pb.id = v_holding.plant_batch_id;

  FOR v_allocation IN
    SELECT allocation.source_silo_id, allocation.quantity, allocation.source_issue_id
    FROM public.plant_batch_source_allocations AS allocation
    WHERE allocation.plant_batch_id = v_holding.plant_batch_id
    ORDER BY allocation.created_at, allocation.id
  LOOP
    v_order := v_order + 1;
    SELECT COALESCE(place.quantity, (SELECT SUM(lot.quantity_qtl) FROM public.godown_lot_inventory AS lot
                                     WHERE lot.godown_id = place.id)) INTO v_source_quantity
    FROM public.storage_places AS place
    WHERE place.id = v_allocation.source_silo_id
      AND place.type IN ('paddy_silo', 'mill_paddy_silo', 'godown', 'godown_silos', 'rice_silo', 'final_rice_silo')
    FOR UPDATE;
    IF NOT FOUND OR COALESCE(v_source_quantity, 0) < v_allocation.quantity THEN
      RAISE EXCEPTION 'Source silo does not have enough quantity';
    END IF;
    UPDATE public.storage_places
    SET quantity = COALESCE(quantity, v_source_quantity, 0) - v_allocation.quantity,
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

    -- Movement record the Silos and Plant screens read: paddy left this silo for the dryer.
    INSERT INTO public.drying_events(
      dryer_id, paddy_silo_id, qty, status, created_at, unloaded_at,
      drying_session_id, plant_batch_id, process, variety,
      paddy_issued_for_production_id, silo_selection_order, dryer_selection_order
    ) VALUES (
      v_holding.dryer_id, v_allocation.source_silo_id, v_allocation.quantity, 'unloaded',
      v_event_at, v_event_at, v_plant_batch.drying_session_id, v_holding.plant_batch_id,
      v_plant_batch.process, v_plant_batch.variety,
      (SELECT issue.id FROM public.paddy_issued_for_production AS issue WHERE issue.id = v_allocation.source_issue_id),
      v_order, 1
    );

    INSERT INTO public.storage_activity_events(
      physical_place_id, event_type, workflow_type, workflow_id, quantity, unit,
      source_place_id, destination_place_id, event_at, metadata, created_by, plant_batch_id
    ) VALUES
    (
      v_allocation.source_silo_id, 'unloaded', 'issue_to_dryer', v_holding.id,
      v_allocation.quantity, 'ton', v_allocation.source_silo_id, v_holding.dryer_id, v_event_at,
      jsonb_build_object('plant_batch_id', v_holding.plant_batch_id, 'holding_entry_id', v_holding.id,
        'process', v_plant_batch.process, 'variety', v_plant_batch.variety, 'lifecycle_version', 'clean_v1'),
      auth.uid(), v_holding.plant_batch_id
    ),
    (
      v_holding.dryer_id, 'loaded', 'issue_to_dryer', v_holding.id,
      v_allocation.quantity, 'ton', v_allocation.source_silo_id, v_holding.dryer_id, v_event_at,
      jsonb_build_object('plant_batch_id', v_holding.plant_batch_id, 'holding_entry_id', v_holding.id,
        'process', v_plant_batch.process, 'variety', v_plant_batch.variety, 'lifecycle_version', 'clean_v1'),
      auth.uid(), v_holding.plant_batch_id
    );
  END LOOP;

  IF v_total_quantity <= 0 OR v_total_quantity <> v_holding.quantity THEN
    RAISE EXCEPTION 'Holding quantity does not match source allocations';
  END IF;

  -- What the machine holds after the deductions and additions entered on the active batch.
  v_net := public.take_transfer_adjustments('issue_to_dryer', v_holding.id, v_holding.dryer_id, v_total_quantity,
    jsonb_build_object('plant_batch_id', v_holding.plant_batch_id));

  UPDATE public.dryer_holding_entries
  SET transferred_at = v_event_at, quantity = v_net
  WHERE id = v_holding.id;

  UPDATE public.storage_places AS place
  SET quantity = COALESCE(place.quantity, 0) + v_net,
      loading_qty_qtl = GREATEST(0, COALESCE(place.loading_qty_qtl, 0) - v_total_quantity),
      activity_status = CASE
        WHEN place.dryer_operating_status = 'running' THEN place.activity_status
        WHEN place.activity_status = 'loading'
          AND COALESCE(place.loading_qty_qtl, 0) - v_total_quantity > 0.0001 THEN 'loading'
        ELSE 'holding'
      END,
      drying_status = 'holding',
      loaded_at = v_event_at,
      loading_process = COALESCE(meta.process, place.loading_process),
      loading_variety = COALESCE(meta.variety, place.loading_variety)
  FROM (SELECT m.process, m.variety FROM public.dryer_holding_metadata(v_holding.dryer_id, v_holding.id) AS m) AS meta
  WHERE place.id = v_holding.dryer_id;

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
    SELECT COALESCE(place.quantity, (SELECT SUM(lot.quantity_qtl) FROM public.godown_lot_inventory AS lot
                                     WHERE lot.godown_id = place.id)) INTO v_source_quantity
    FROM public.storage_places AS place
    WHERE place.id = v_allocation.source_silo_id
      AND place.type IN ('paddy_silo', 'mill_paddy_silo', 'godown', 'godown_silos', 'rice_silo', 'final_rice_silo')
    FOR UPDATE;
    IF NOT FOUND OR COALESCE(v_source_quantity, 0) < v_allocation.quantity THEN
      RAISE EXCEPTION 'Source silo does not have enough quantity';
    END IF;
    UPDATE public.storage_places
    SET quantity = COALESCE(quantity, v_source_quantity, 0) - v_allocation.quantity,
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

CREATE OR REPLACE FUNCTION public.start_unload_cooker(p_cooker_operation_id uuid, p_allocations jsonb)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_operation public.cooker_operations;
  v_batch public.cooked_plant_batches;
  v_item record;
  v_unload_id uuid;
  v_total numeric := 0;
  v_event_at timestamptz := now();
  v_batch_number integer;
  v_place public.storage_places;
BEGIN
  IF NOT public.is_staff(auth.uid()) THEN
    RAISE EXCEPTION 'Only mill staff can do this';
  END IF;
  SELECT * INTO v_operation
  FROM public.cooker_operations
  WHERE id = p_cooker_operation_id
  FOR UPDATE;

  IF NOT FOUND OR v_operation.status NOT IN ('issued', 'cooking', 'completed') THEN
    RAISE EXCEPTION 'Cooker operation is not ready to unload';
  END IF;

  SELECT * INTO v_batch
  FROM public.cooked_plant_batches
  WHERE cooker_operation_id = p_cooker_operation_id
    AND status = 'active'
  FOR UPDATE;

  IF NOT FOUND THEN
    SELECT nextval('public.cooked_plant_batch_seq') INTO v_batch_number;
    INSERT INTO public.cooked_plant_batches(
      cooker_operation_id,
      paddy_batch_id,
      dried_plant_batch_id,
      batch_number,
      total_quantity,
      remaining_quantity,
      process,
      process_done,
      variety
    ) VALUES (
      p_cooker_operation_id,
      v_operation.paddy_batch_id,
      v_operation.dried_plant_batch_id,
      v_batch_number,
      v_operation.quantity,
      v_operation.quantity,
      v_operation.process,
      v_operation.process_done,
      COALESCE(v_operation.source_variety, 'Unknown')
    )
    RETURNING * INTO v_batch;
  END IF;

  SELECT COALESCE(SUM((item->>'quantity')::numeric), 0)
  INTO v_total
  FROM jsonb_array_elements(p_allocations) item;

  IF v_total <= 0 OR v_total > v_batch.remaining_quantity + 0.0001 THEN
    RAISE EXCEPTION 'Cooker unload quantity is invalid';
  END IF;

  -- Every place this unload touches is locked in one fixed order.
  PERFORM 1 FROM public.storage_places
  WHERE id = v_operation.cooker_id
     OR id IN (SELECT NULLIF(item->>'destination_silo_id', '')::uuid FROM jsonb_array_elements(p_allocations) AS item)
  ORDER BY id
  FOR UPDATE;

  IF v_operation.status = 'cooking' THEN
    UPDATE public.cooker_runs
    SET ended_at = v_event_at
    WHERE cooker_operation_id = p_cooker_operation_id
      AND ended_at IS NULL;
  END IF;

  INSERT INTO public.cooker_unload_batches(
    cooked_plant_batch_id,
    cooker_operation_id,
    cooker_id,
    unload_quantity,
    started_at
  ) VALUES (
    v_batch.id,
    p_cooker_operation_id,
    v_operation.cooker_id,
    v_total,
    v_event_at
  )
  RETURNING id INTO v_unload_id;

  FOR v_item IN
    SELECT
      (item->>'destination_silo_id')::uuid AS destination_silo_id,
      (item->>'quantity')::numeric AS quantity
    FROM jsonb_array_elements(p_allocations) item
  LOOP
    IF v_item.destination_silo_id IS NULL OR COALESCE(v_item.quantity, 0) <= 0 THEN
      RAISE EXCEPTION 'Every unload destination needs a place and a quantity';
    END IF;
    SELECT * INTO v_place
    FROM public.storage_places
    WHERE id = v_item.destination_silo_id
      AND type IN ('paddy_silo', 'mill_paddy_silo', 'godown', 'godown_silos', 'dryer', 'cooker', 'boiler', 'rice_silo', 'final_rice_silo')
      AND id <> v_operation.cooker_id
    FOR UPDATE;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Invalid Cooker unload destination';
    END IF;

    -- Room is checked before anything starts, counting loads already on their way in,
    -- so an unload can never start into a place that cannot take it.
    IF v_place.capacity IS NOT NULL
       AND COALESCE(v_place.quantity, 0) + COALESCE(v_place.loading_qty_qtl, 0) + v_item.quantity > v_place.capacity + 0.0001 THEN
      RAISE EXCEPTION '% has room for only % ton', v_place.name,
        round(GREATEST(v_place.capacity - COALESCE(v_place.quantity, 0) - COALESCE(v_place.loading_qty_qtl, 0), 0), 3);
    END IF;

    INSERT INTO public.cooker_unload_destinations(
      cooker_unload_batch_id,
      target_silo_id,
      quantity
    ) VALUES (
      v_unload_id,
      v_item.destination_silo_id,
      v_item.quantity
    );

    UPDATE public.storage_places
    SET activity_status = 'loading',
        loading_qty_qtl = COALESCE(loading_qty_qtl, 0) + v_item.quantity,
        loading_process = COALESCE(v_operation.process, loading_process),
        loading_variety = COALESCE(v_operation.source_variety, loading_variety),
        loaded_at = v_event_at
    WHERE id = v_item.destination_silo_id;

    INSERT INTO public.storage_activity_events(
      physical_place_id,
      event_type,
      workflow_type,
      workflow_id,
      quantity,
      unit,
      source_place_id,
      destination_place_id,
      event_at,
      metadata,
      created_by
    ) VALUES (
      v_item.destination_silo_id,
      'loading_started',
      'cooker_unload',
      p_cooker_operation_id,
      v_item.quantity,
      'ton',
      v_operation.cooker_id,
      v_item.destination_silo_id,
      v_event_at,
      jsonb_build_object(
        'process', v_operation.process,
        'variety', v_operation.source_variety,
        'process_done', v_operation.process_done
      ),
      auth.uid()
    );
  END LOOP;

  UPDATE public.cooker_operations
  SET status = 'unloading',
      cooking_completed_at = COALESCE(cooking_completed_at, v_event_at),
      unload_started_at = v_event_at,
      updated_at = v_event_at
  WHERE id = p_cooker_operation_id;

  UPDATE public.storage_places
    SET activity_status = 'unloading',
      unloading_qty = COALESCE(unloading_qty, 0) + v_total
  WHERE id = v_operation.cooker_id;

  INSERT INTO public.storage_activity_events(
    physical_place_id,
    event_type,
    workflow_type,
    workflow_id,
    quantity,
    unit,
    source_place_id,
    destination_place_id,
    event_at,
    created_by
  ) VALUES (
    v_operation.cooker_id,
    'unloading_started',
    'cooker_unload',
    p_cooker_operation_id,
    v_total,
    'ton',
    v_operation.cooker_id,
    NULL,
    v_event_at,
    auth.uid()
  );

  RETURN true;
END;
$function$;

CREATE OR REPLACE FUNCTION public.start_unload_batch(p_dried_batch_id uuid, p_unload_quantity numeric, p_allocations jsonb)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_active_batch_id uuid;
  v_batch public.dried_plant_batches;
  v_allocation record;
  v_sum_allocations numeric(12,3) := 0;
  v_pending numeric(12,3) := 0;
  v_remaining numeric(12,3);
  v_batch_process text;
  v_batch_variety text;
  v_event_at timestamptz := now();
  v_place public.storage_places;
BEGIN
  IF NOT public.is_staff(auth.uid()) THEN
    RAISE EXCEPTION 'Only mill staff can do this';
  END IF;
  SELECT batch.* INTO v_batch
  FROM public.dried_plant_batches AS batch
  WHERE batch.id = p_dried_batch_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Dried plant batch not found';
  END IF;

  -- Every place this unload touches is locked in one fixed order.
  PERFORM 1 FROM public.storage_places
  WHERE id = v_batch.dryer_id
     OR id IN (SELECT NULLIF(alloc->>'target_silo_id', '')::uuid
               FROM jsonb_array_elements(COALESCE(p_allocations, '[]'::jsonb)) AS alloc)
  ORDER BY id
  FOR UPDATE;

  IF COALESCE(p_unload_quantity, 0) <= 0 THEN
    RAISE EXCEPTION 'Unload quantity must be greater than zero';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.dryer_runs AS run
    WHERE run.dryer_id = v_batch.dryer_id AND run.ended_at IS NULL
  ) THEN
    RAISE EXCEPTION 'Stop the Dryer before unloading it';
  END IF;

  SELECT COALESCE(SUM((alloc->>'quantity')::numeric), 0)
  INTO v_sum_allocations
  FROM jsonb_array_elements(COALESCE(p_allocations, '[]'::jsonb)) AS alloc;
  IF ABS(v_sum_allocations - p_unload_quantity) > 0.0001 THEN
    RAISE EXCEPTION 'Allocated quantity (%) does not match unload quantity (%)', v_sum_allocations, p_unload_quantity;
  END IF;

  SELECT COALESCE(SUM(unload.unload_quantity), 0) INTO v_pending
  FROM public.active_unload_batches AS unload
  WHERE unload.dried_plant_batch_id = p_dried_batch_id AND unload.status = 'transfer_pending';

  v_remaining := COALESCE(v_batch.remaining_quantity, v_batch.total_quantity - COALESCE(v_batch.unloaded_quantity, 0)) - v_pending;
  IF p_unload_quantity > v_remaining + 0.0001 THEN
    RAISE EXCEPTION 'Only % is left in this batch to unload', GREATEST(v_remaining, 0);
  END IF;

  v_batch_process := NULLIF(trim(COALESCE(v_batch.process, '')), '');
  v_batch_variety := NULLIF(trim(COALESCE(v_batch.variety, '')), '');
  IF v_batch_process IS NULL OR v_batch_variety IS NULL THEN
    SELECT COALESCE(v_batch_process, MIN(NULLIF(trim(de.process), ''))),
           COALESCE(v_batch_variety, MIN(NULLIF(trim(de.variety), '')))
    INTO v_batch_process, v_batch_variety
    FROM public.dried_plant_batch_sources dpbs
    JOIN public.drying_events de ON de.plant_batch_id = dpbs.plant_batch_id
    WHERE dpbs.dried_plant_batch_id = p_dried_batch_id;
  END IF;

  INSERT INTO public.active_unload_batches (
    dried_plant_batch_id, dryer_id, status, unload_quantity, started_at
  ) VALUES (
    p_dried_batch_id, v_batch.dryer_id, 'transfer_pending', p_unload_quantity, v_event_at
  )
  RETURNING id INTO v_active_batch_id;

  FOR v_allocation IN
    SELECT
      (alloc->>'target_silo_id')::uuid AS target_silo_id,
      (alloc->>'quantity')::numeric AS quantity,
      NULLIF(trim(COALESCE(alloc->>'lot_number', '')), '') AS lot_number
    FROM jsonb_array_elements(COALESCE(p_allocations, '[]'::jsonb)) AS alloc
  LOOP
    IF v_allocation.target_silo_id IS NULL OR COALESCE(v_allocation.quantity, 0) <= 0 THEN
      RAISE EXCEPTION 'Every unload destination needs a silo and a quantity';
    END IF;
    IF v_allocation.target_silo_id = v_batch.dryer_id THEN
      RAISE EXCEPTION 'A Dryer cannot be unloaded into itself';
    END IF;

    -- Room left counts what is already on its way there, the same as the screen shows.
    SELECT * INTO v_place FROM public.storage_places WHERE id = v_allocation.target_silo_id FOR UPDATE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Unload destination not found';
    END IF;
    IF v_place.capacity IS NOT NULL
       AND COALESCE(v_place.quantity, 0) + COALESCE(v_place.loading_qty_qtl, 0) + v_allocation.quantity > v_place.capacity + 0.0001 THEN
      RAISE EXCEPTION '% has room for only % ton', v_place.name,
        round(GREATEST(v_place.capacity - COALESCE(v_place.quantity, 0) - COALESCE(v_place.loading_qty_qtl, 0), 0), 3);
    END IF;

    INSERT INTO public.active_unload_destinations (
      active_unload_batch_id, target_silo_id, quantity, lot_number
    ) VALUES (
      v_active_batch_id, v_allocation.target_silo_id, v_allocation.quantity, v_allocation.lot_number
    );

    UPDATE public.storage_places
    SET activity_status = 'loading',
        loading_qty_qtl = COALESCE(loading_qty_qtl, 0) + v_allocation.quantity,
        loading_process = CASE WHEN COALESCE(quantity, 0) <= 0 THEN COALESCE(v_batch_process, loading_process) ELSE loading_process END,
        loading_variety = CASE WHEN COALESCE(quantity, 0) <= 0 THEN COALESCE(v_batch_variety, loading_variety) ELSE loading_variety END
    WHERE id = v_allocation.target_silo_id;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Unload destination not found';
    END IF;
  END LOOP;

  UPDATE public.dried_plant_batches
  SET transfer_pending_at = v_event_at, updated_at = v_event_at
  WHERE id = p_dried_batch_id;

  UPDATE public.storage_places
  SET drying_status = 'unloading',
      activity_status = 'unloading',
      unloading_qty = COALESCE(unloading_qty, 0) + p_unload_quantity
  WHERE id = v_batch.dryer_id;

  RETURN v_active_batch_id::text;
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
    IF EXISTS (SELECT 1 FROM public.storage_places AS place WHERE place.id = v_dest.target_silo_id AND place.type = 'godown') THEN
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

CREATE OR REPLACE FUNCTION public.issue_mill_batch(p_source_silo_id uuid, p_lots jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_silo public.storage_places;
  v_lot jsonb;
  v_qty numeric;
  v_total numeric := 0;
  v_number integer;
  v_name text;
  v_transfer_id uuid := gen_random_uuid();
  v_event_at timestamptz := now();
  v_event_id uuid;
  v_first_event_id uuid;
  v_issue_id uuid;
  v_paddy_batch_id uuid;
  v_main_issue_id uuid;
  v_main_paddy_batch_id uuid;
  v_plant_batch_id uuid;
  v_cooked_batch_id uuid;
  v_process text;
  v_variety text;
  v_sources jsonb := '[]'::jsonb;
BEGIN
  IF NOT public.is_staff(auth.uid()) THEN
    RAISE EXCEPTION 'Only mill staff can issue to the mill';
  END IF;
  IF jsonb_typeof(p_lots) IS DISTINCT FROM 'array' OR jsonb_array_length(p_lots) = 0 THEN
    RAISE EXCEPTION 'Nothing to issue to the mill';
  END IF;
  SELECT * INTO v_silo FROM public.storage_places WHERE id = p_source_silo_id FOR UPDATE;
  IF v_silo.id IS NULL OR v_silo.type <> 'mill_paddy_silo' THEN
    RAISE EXCEPTION 'Issue to the mill from a Mill paddy silo';
  END IF;
  PERFORM public.assert_storage_locations_available(ARRAY[p_source_silo_id]);

  SELECT COALESCE(SUM(COALESCE(NULLIF(lot->>'quantity', '')::numeric, 0)), 0)
  INTO v_total FROM jsonb_array_elements(p_lots) AS lot;
  IF v_total <= 0 THEN
    RAISE EXCEPTION 'Quantity must be greater than zero';
  END IF;
  IF v_total > COALESCE(v_silo.quantity, 0) + 0.0001 THEN
    RAISE EXCEPTION 'Only % is in % to issue', COALESCE(v_silo.quantity, 0), v_silo.name;
  END IF;
  IF v_total > COALESCE(v_silo.quantity, 0) - public.storage_place_reserved(p_source_silo_id) + 0.0001 THEN
    RAISE EXCEPTION 'Only % ton is free to issue from %; the rest is waiting for Transfer Complete',
      round(GREATEST(0, COALESCE(v_silo.quantity, 0) - public.storage_place_reserved(p_source_silo_id)), 3), v_silo.name;
  END IF;

  v_number := nextval('public.mill_batch_seq');
  v_name := 'MB' || v_number;

  FOR v_lot IN
    SELECT lot FROM jsonb_array_elements(p_lots) AS lot
    ORDER BY COALESCE(NULLIF(lot->>'quantity', '')::numeric, 0) DESC
  LOOP
    v_qty := COALESCE(NULLIF(v_lot->>'quantity', '')::numeric, 0);
    CONTINUE WHEN v_qty <= 0;
    v_plant_batch_id := (SELECT batch.id FROM public.plant_batches AS batch
      WHERE batch.id = NULLIF(v_lot->>'plant_batch_id', '')::uuid);
    v_cooked_batch_id := (SELECT batch.id FROM public.cooked_plant_batches AS batch
      WHERE batch.id = NULLIF(v_lot->>'cooked_plant_batch_id', '')::uuid);
    -- The paddy batch a lot came from: its own issue, else what its plant or cooking batch records.
    v_issue_id := (SELECT issue.id FROM public.paddy_issued_for_production AS issue
      WHERE issue.id = NULLIF(v_lot->>'paddy_issued_for_production_id', '')::uuid);
    IF v_issue_id IS NULL AND v_plant_batch_id IS NOT NULL THEN
      SELECT allocation.source_issue_id INTO v_issue_id
      FROM public.plant_batch_source_allocations AS allocation
      WHERE allocation.plant_batch_id = v_plant_batch_id AND allocation.source_issue_id IS NOT NULL
      ORDER BY allocation.quantity DESC LIMIT 1;
      v_issue_id := COALESCE(v_issue_id, (SELECT issue.id FROM public.plant_batches AS batch
        JOIN public.paddy_issued_for_production AS issue ON issue.id = batch.originating_issue_id
        WHERE batch.id = v_plant_batch_id));
    END IF;
    v_paddy_batch_id := COALESCE(
      (SELECT issue.batch_id FROM public.paddy_issued_for_production AS issue WHERE issue.id = v_issue_id),
      (SELECT paddy.id FROM public.plant_batches AS batch
        JOIN public.paddy_batches AS paddy ON paddy.id = batch.paddy_batch_id WHERE batch.id = v_plant_batch_id),
      (SELECT paddy.id FROM public.cooked_plant_batches AS batch
        JOIN public.paddy_batches AS paddy ON paddy.id = batch.paddy_batch_id WHERE batch.id = v_cooked_batch_id),
      (SELECT paddy.id FROM public.cooked_plant_batch_sources AS source
        JOIN public.paddy_batches AS paddy ON paddy.id = source.paddy_batch_id
        WHERE source.cooked_plant_batch_id = v_cooked_batch_id ORDER BY source.quantity DESC LIMIT 1)
    );
    IF v_main_paddy_batch_id IS NULL AND v_paddy_batch_id IS NOT NULL THEN
      v_main_paddy_batch_id := v_paddy_batch_id;
      v_main_issue_id := COALESCE(v_issue_id, (SELECT issue.id FROM public.paddy_issued_for_production AS issue
        WHERE issue.batch_id = v_paddy_batch_id ORDER BY issue.created_at DESC LIMIT 1));
    END IF;

    -- Left the silo for the mill.
    INSERT INTO public.drying_events(
      paddy_silo_id, unload_silo_id, qty, status, created_at, unloaded_at,
      process, variety, process_done, issued_group_key,
      plant_batch_id, dried_plant_batch_id, cooked_plant_batch_id, paddy_issued_for_production_id
    ) VALUES (
      p_source_silo_id, NULL, v_qty, 'unloaded', v_event_at, v_event_at,
      NULLIF(trim(COALESCE(v_lot->>'process', '')), ''),
      NULLIF(trim(COALESCE(v_lot->>'variety', '')), ''),
      NULLIF(trim(COALESCE(v_lot->>'process_done', '')), ''),
      v_name,
      v_plant_batch_id,
      (SELECT batch.id FROM public.dried_plant_batches AS batch WHERE batch.id = NULLIF(v_lot->>'dried_plant_batch_id', '')::uuid),
      v_cooked_batch_id,
      v_issue_id
    ) RETURNING id INTO v_event_id;
    v_first_event_id := COALESCE(v_first_event_id, v_event_id);
    v_sources := v_sources || jsonb_build_object(
      'event_id', v_event_id,
      'paddy_batch_id', v_paddy_batch_id,
      'batch_name', trim(COALESCE(v_lot->>'batch_name', '')),
      'lot_number', trim(COALESCE(v_lot->>'lot_number', ''))
    );
  END LOOP;

  IF v_main_issue_id IS NULL OR v_main_paddy_batch_id IS NULL THEN
    RAISE EXCEPTION 'Cannot issue to the mill because the paddy batch this grain came from is not recorded';
  END IF;

  -- A batch of several processes or varieties names them all, the largest first.
  SELECT string_agg(part.value, ', ' ORDER BY part.quantity DESC, part.value) INTO v_process
  FROM (
    SELECT public.mill_process_token(lot->>'process') AS value,
           SUM(COALESCE(NULLIF(lot->>'quantity', '')::numeric, 0)) AS quantity
    FROM jsonb_array_elements(p_lots) AS lot
    WHERE public.mill_process_token(lot->>'process') <> ''
    GROUP BY 1
  ) AS part;
  SELECT string_agg(part.value, ', ' ORDER BY part.quantity DESC, part.value) INTO v_variety
  FROM (
    SELECT trim(lot->>'variety') AS value,
           SUM(COALESCE(NULLIF(lot->>'quantity', '')::numeric, 0)) AS quantity
    FROM jsonb_array_elements(p_lots) AS lot
    WHERE trim(COALESCE(lot->>'variety', '')) <> ''
    GROUP BY 1
  ) AS part;

  INSERT INTO public.mill_transfers(
    id, mb_number, source_silo_id, source_event_id, paddy_batch_id, paddy_issued_for_production_id,
    batch_number, quantity, variety, process, issued_at
  ) VALUES (
    v_transfer_id, v_number, p_source_silo_id, v_first_event_id, v_main_paddy_batch_id, v_main_issue_id,
    v_name, v_total,
    COALESCE(v_variety, '—'),
    COALESCE(v_process, 'raw rice'),
    v_event_at
  );

  INSERT INTO public.mill_batch_sources(
    mill_transfer_id, quantity, batch_name, variety, process, process_done, lot_number,
    paddy_batch_id, paddy_issued_for_production_id, plant_batch_id, dried_plant_batch_id,
    cooked_plant_batch_id, source_event_id, created_at
  )
  SELECT v_transfer_id, event.qty, NULLIF(source->>'batch_name', ''), event.variety, event.process,
         event.process_done, NULLIF(source->>'lot_number', ''),
         NULLIF(source->>'paddy_batch_id', '')::uuid,
         event.paddy_issued_for_production_id, event.plant_batch_id, event.dried_plant_batch_id,
         event.cooked_plant_batch_id, event.id, v_event_at
  FROM jsonb_array_elements(v_sources) AS source
  JOIN public.drying_events AS event ON event.id = (source->>'event_id')::uuid;

  UPDATE public.storage_places
  SET quantity = GREATEST(0, COALESCE(quantity, 0) - v_total),
      activity_status = 'unloading',
      unloading_qty = COALESCE(unloading_qty, 0) + v_total
  WHERE id = p_source_silo_id;

  INSERT INTO public.storage_activity_events(
    physical_place_id, event_type, workflow_type, workflow_id, quantity, unit,
    source_place_id, destination_place_id, event_at, metadata, created_by
  ) VALUES (
    p_source_silo_id, 'unloading_started', 'issue_to_mill', v_transfer_id, v_total, 'ton',
    p_source_silo_id, NULL, v_event_at,
    jsonb_build_object('destination_name', 'To Mill', 'batch_name', v_name), auth.uid()
  );
  RETURN v_transfer_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.issue_to_mill(p_source_silo_id uuid, p_source_event_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_event public.drying_events;
  v_issue public.paddy_issued_for_production;
  v_batch public.paddy_batches;
  v_transfer_id uuid;
  v_new_issue_id uuid;
  v_silo_qty numeric;
  v_issue_name text;
  v_event_at timestamptz := now();
BEGIN
  IF NOT public.is_staff(auth.uid()) THEN
    RAISE EXCEPTION 'Only mill staff can issue to the mill';
  END IF;
  SELECT * INTO v_event FROM public.drying_events WHERE id = p_source_event_id AND status = 'unloaded' FOR UPDATE;
  IF NOT FOUND OR v_event.unload_silo_id <> p_source_silo_id THEN RAISE EXCEPTION 'Selected Mill source batch is not eligible'; END IF;
  SELECT quantity INTO v_silo_qty FROM public.storage_places WHERE id = p_source_silo_id AND type = 'mill_paddy_silo' FOR UPDATE;
  IF NOT FOUND OR COALESCE(v_silo_qty, 0) < v_event.qty THEN RAISE EXCEPTION 'Mill Paddy Silo does not have enough quantity'; END IF;
  SELECT * INTO v_issue FROM public.paddy_issued_for_production WHERE id = v_event.paddy_issued_for_production_id;
  SELECT * INTO v_batch FROM public.paddy_batches WHERE id = v_issue.batch_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Selected source batch is missing paddy batch data'; END IF;
  v_issue_name := 'MILL BATCH ' || to_char(v_event_at, 'YYYYMMDDHH24MISSMS') || '-' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 6);
  INSERT INTO public.paddy_issued_for_production(batch_id, issued_qty, issued_date, issue_name, issued_at, process)
  VALUES(v_batch.id, v_event.qty, v_event_at, v_issue_name, v_event_at, COALESCE(v_event.process, v_issue.process, 'raw rice')) RETURNING id INTO v_new_issue_id;
  INSERT INTO public.mill_transfers(source_silo_id, source_event_id, paddy_batch_id, paddy_issued_for_production_id, batch_number, quantity, variety, process, issued_at)
  VALUES(p_source_silo_id, p_source_event_id, v_batch.id, v_new_issue_id, v_issue_name, v_event.qty, COALESCE(v_event.variety, v_batch.variety), COALESCE(v_event.process, v_issue.process, 'raw rice'), v_event_at)
  RETURNING id INTO v_transfer_id;
  UPDATE public.drying_events SET status = 'issued_to_production' WHERE id = p_source_event_id;
  UPDATE public.storage_places SET quantity = quantity - v_event.qty, activity_status = 'unloading', unloading_qty = COALESCE(unloading_qty, 0) + v_event.qty WHERE id = p_source_silo_id;
  INSERT INTO public.storage_activity_events(physical_place_id,event_type,workflow_type,workflow_id,quantity,unit,source_place_id,destination_place_id,event_at,metadata,created_by)
  VALUES(p_source_silo_id, 'unloading_started', 'issue_to_mill', v_transfer_id, v_event.qty, 'ton', p_source_silo_id, NULL, v_event_at,
    jsonb_build_object('destination_name','To Mill','variety',COALESCE(v_event.variety, v_batch.variety),'process',COALESCE(v_event.process, v_issue.process, 'raw rice')), auth.uid());
  RETURN v_transfer_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.complete_mill_batch(p_mill_transfer_id uuid, p_destinations jsonb)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_kinds text[] := ARRAY['godown', 'paddy_silo', 'mill_paddy_silo', 'godown_silos', 'dryer', 'cooker', 'boiler', 'rice_silo', 'final_rice_silo'];
  v_transfer public.mill_transfers;
  v_main public.mill_batch_sources;
  v_place public.storage_places;
  v_destination jsonb;
  v_qty numeric;
  v_total numeric := 0;
  v_event_at timestamptz := now();
  v_event_id uuid;
  v_places integer;
  v_types text[];
  v_excluded uuid[];
  v_net numeric;
BEGIN
  IF NOT public.is_staff(auth.uid()) THEN
    RAISE EXCEPTION 'Only mill staff can complete a Mill Batch';
  END IF;
  SELECT * INTO v_transfer FROM public.mill_transfers WHERE id = p_mill_transfer_id FOR UPDATE;
  IF NOT FOUND OR v_transfer.status <> 'issued' THEN
    RAISE EXCEPTION 'This Mill Batch is not going to the mill';
  END IF;
  IF jsonb_typeof(p_destinations) IS DISTINCT FROM 'array' OR jsonb_array_length(p_destinations) = 0 THEN
    RAISE EXCEPTION 'Choose where the rice is stored';
  END IF;
  SELECT count(DISTINCT destination->>'place_id'), COALESCE(SUM(COALESCE(NULLIF(destination->>'quantity', '')::numeric, 0)), 0)
  INTO v_places, v_total FROM jsonb_array_elements(p_destinations) AS destination;
  IF v_places <> jsonb_array_length(p_destinations) THEN
    RAISE EXCEPTION 'Each place can be chosen once';
  END IF;
  IF v_total <= 0 THEN
    RAISE EXCEPTION 'Quantity must be greater than zero';
  END IF;
  IF v_total > v_transfer.quantity + 0.0001 THEN
    RAISE EXCEPTION 'Only % went into the mill for %', v_transfer.quantity, v_transfer.batch_number;
  END IF;

  SELECT * INTO v_main FROM public.mill_batch_sources
  WHERE mill_transfer_id = p_mill_transfer_id ORDER BY quantity DESC, created_at LIMIT 1;

  -- The places Settings allows from the Mill; rice silos until the mill chooses.
  SELECT rule.destination_types, rule.excluded_ids INTO v_types, v_excluded
  FROM public.transfer_destination_rules AS rule WHERE rule.source_type = 'mill';
  IF NOT FOUND THEN
    v_types := ARRAY['rice_silo'];
    v_excluded := '{}'::uuid[];
  END IF;

  PERFORM 1 FROM public.storage_places
  WHERE id IN (SELECT NULLIF(destination->>'place_id', '')::uuid FROM jsonb_array_elements(p_destinations) AS destination)
  ORDER BY id FOR UPDATE;

  FOR v_destination IN SELECT value FROM jsonb_array_elements(p_destinations)
  LOOP
    v_qty := COALESCE(NULLIF(v_destination->>'quantity', '')::numeric, 0);
    IF v_qty <= 0 THEN
      RAISE EXCEPTION 'Enter a quantity for every place chosen';
    END IF;
    SELECT * INTO v_place FROM public.storage_places WHERE id = NULLIF(v_destination->>'place_id', '')::uuid;
    IF v_place.id IS NULL OR NOT (v_place.type = ANY (v_kinds)) THEN
      RAISE EXCEPTION 'This place cannot store rice from the mill';
    END IF;
    IF NOT (v_place.type = ANY (v_types)) OR v_place.id = ANY (COALESCE(v_excluded, '{}'::uuid[])) THEN
      RAISE EXCEPTION '% is not allowed from the Mill in Settings', v_place.name;
    END IF;
    PERFORM public.assert_storage_locations_available(ARRAY[v_place.id]);

    -- What arrives after the deductions and additions entered for this place.
    v_net := public.take_transfer_adjustments('mill', p_mill_transfer_id, v_place.id, v_qty,
      jsonb_build_object('source_place_id', v_transfer.source_silo_id, 'mill_transfer_id', p_mill_transfer_id));
    -- Room is checked on what arrives, so an addition cannot overfill the place.
    IF v_place.capacity IS NOT NULL AND COALESCE(v_place.quantity, 0) + v_net > v_place.capacity + 0.0001 THEN
      RAISE EXCEPTION '% does not have enough room left for % ton', v_place.name, v_net;
    END IF;

    -- Arrived from the mill; the MB name is the stored batch name and stays with the stock.
    INSERT INTO public.drying_events(
      paddy_silo_id, unload_silo_id, qty, status, created_at, unloaded_at,
      process, variety, process_done, issued_group_key,
      plant_batch_id, dried_plant_batch_id, cooked_plant_batch_id, paddy_issued_for_production_id,
      rice_stage
    ) VALUES (
      NULL, v_place.id, v_net, 'unloaded', v_event_at, v_event_at,
      v_transfer.process, NULLIF(v_transfer.variety, '—'), v_main.process_done, v_transfer.batch_number,
      v_main.plant_batch_id, v_main.dried_plant_batch_id, v_main.cooked_plant_batch_id,
      v_transfer.paddy_issued_for_production_id, 'unpolished'
    ) RETURNING id INTO v_event_id;

    IF v_place.type IN ('godown', 'godown_silos') THEN
      INSERT INTO public.godown_lot_inventory (godown_id, lot_number, quantity_qtl)
      VALUES (v_place.id, v_transfer.batch_number, v_net)
      ON CONFLICT (godown_id, lot_number) DO UPDATE
      SET quantity_qtl = godown_lot_inventory.quantity_qtl + EXCLUDED.quantity_qtl,
          updated_at = v_event_at;
    END IF;

    -- Into a dryer, cooker or boiler it arrives as a load that machine can start.
    IF v_place.type IN ('dryer', 'cooker', 'boiler') THEN
      PERFORM public.receive_into_machine(
        v_place.id, v_net, v_transfer.source_silo_id,
        CASE WHEN v_main.cooked_plant_batch_id IS NOT NULL THEN 'cooked_plant_batch'
             WHEN v_main.dried_plant_batch_id IS NOT NULL THEN 'dried_plant_batch'
             ELSE 'paddy_batch' END,
        COALESCE(v_main.cooked_plant_batch_id, v_main.dried_plant_batch_id, v_transfer.paddy_batch_id),
        v_event_at
      );
    END IF;

    UPDATE public.storage_places
    SET quantity = COALESCE(quantity, 0) + v_net, loaded_at = v_event_at
    WHERE id = v_place.id;

    INSERT INTO public.mill_batch_destinations(mill_transfer_id, storage_place_id, quantity, arrival_event_id, created_at)
    VALUES (p_mill_transfer_id, v_place.id, v_net, v_event_id, v_event_at);

    INSERT INTO public.storage_activity_events(
      physical_place_id, event_type, workflow_type, workflow_id, quantity, unit,
      source_place_id, destination_place_id, event_at, metadata, created_by
    ) VALUES (
      v_place.id, 'loaded', 'issue_to_mill', p_mill_transfer_id, v_net, 'ton',
      v_transfer.source_silo_id, v_place.id, v_event_at,
      jsonb_build_object('source_name', 'Mill', 'batch_name', v_transfer.batch_number,
        'variety', v_transfer.variety, 'process', v_transfer.process), auth.uid()
    );
  END LOOP;

  UPDATE public.mill_transfers SET status = 'completed', completed_at = v_event_at WHERE id = p_mill_transfer_id;
  UPDATE public.storage_places
  SET activity_status = CASE
        WHEN COALESCE(unloading_qty, 0) - v_transfer.quantity > 0.0001 THEN 'unloading'
        WHEN COALESCE(loading_qty_qtl, 0) > 0.0001 THEN 'loading'
        ELSE 'holding' END,
      unloading_qty = GREATEST(0, COALESCE(unloading_qty, 0) - v_transfer.quantity)
  WHERE id = v_transfer.source_silo_id;
  INSERT INTO public.storage_activity_events(
    physical_place_id, event_type, workflow_type, workflow_id, quantity, unit,
    source_place_id, destination_place_id, event_at, metadata, created_by
  ) VALUES (
    v_transfer.source_silo_id, 'unloaded', 'issue_to_mill', p_mill_transfer_id, v_transfer.quantity, 'ton',
    v_transfer.source_silo_id, NULL, v_event_at,
    jsonb_build_object('destination_name', 'Mill', 'batch_name', v_transfer.batch_number,
      'variety', v_transfer.variety, 'process', v_transfer.process), auth.uid()
  );
  RETURN true;
END;
$function$;

CREATE OR REPLACE FUNCTION public.complete_mill_transfer(p_mill_transfer_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_transfer public.mill_transfers;
  v_event_at timestamptz := now();
BEGIN
  IF NOT public.is_staff(auth.uid()) THEN
    RAISE EXCEPTION 'Only mill staff can do this';
  END IF;
  SELECT * INTO v_transfer FROM public.mill_transfers WHERE id = p_mill_transfer_id FOR UPDATE;
  IF NOT FOUND OR v_transfer.status <> 'issued' THEN RAISE EXCEPTION 'Mill transfer is not going to the Mill'; END IF;
  UPDATE public.mill_transfers SET status = 'completed', completed_at = v_event_at WHERE id = p_mill_transfer_id;
  UPDATE public.storage_places
  SET activity_status = CASE
        WHEN COALESCE(unloading_qty, 0) - v_transfer.quantity > 0.0001 THEN 'unloading'
        WHEN COALESCE(loading_qty_qtl, 0) > 0.0001 THEN 'loading'
        ELSE 'holding' END,
      unloading_qty = GREATEST(0, COALESCE(unloading_qty, 0) - v_transfer.quantity)
  WHERE id = v_transfer.source_silo_id;
  INSERT INTO public.storage_activity_events(physical_place_id,event_type,workflow_type,workflow_id,quantity,unit,source_place_id,destination_place_id,event_at,metadata,created_by)
  VALUES(v_transfer.source_silo_id, 'unloaded', 'issue_to_mill', p_mill_transfer_id, v_transfer.quantity, 'ton', v_transfer.source_silo_id, NULL, v_event_at,
    jsonb_build_object('destination_name','Mill','variety',v_transfer.variety,'process',v_transfer.process), auth.uid());
  RETURN true;
END;
$function$;

CREATE OR REPLACE FUNCTION public.record_rice_sale(_sale_date date, _dispatch_type dispatch_type, _customer_id uuid, _party_id uuid, _agency_id uuid, _quantity_qtl numeric, _rate numeric, _total_amount numeric, _truck_number text, _notes text, _source_place_id uuid, _lots jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_source public.storage_places;
  v_source_qty numeric;
  v_total numeric := 0;
  v_sale_id uuid;
  v_lot jsonb;
  v_qty numeric;
  v_destination_id uuid;
  v_available numeric;
  v_event_at timestamptz := now();
  v_kinds text[];
  v_excluded uuid[];
BEGIN
  IF NOT public.is_staff(auth.uid()) THEN
    RAISE EXCEPTION 'Only mill staff can record a sale';
  END IF;
  IF COALESCE(_quantity_qtl, 0) <= 0 THEN
    RAISE EXCEPTION 'Quantity must be positive';
  END IF;
  IF jsonb_typeof(_lots) IS DISTINCT FROM 'array' OR jsonb_array_length(_lots) = 0 THEN
    RAISE EXCEPTION 'Choose the rice to load';
  END IF;

  SELECT * INTO v_source FROM public.storage_places WHERE id = _source_place_id FOR UPDATE;
  IF v_source.id IS NULL
     OR v_source.type NOT IN ('godown', 'paddy_silo', 'mill_paddy_silo', 'godown_silos', 'dryer', 'cooker', 'boiler', 'rice_silo', 'final_rice_silo') THEN
    RAISE EXCEPTION 'A sale cannot be loaded from this place';
  END IF;

  -- The places Sales may load from are picked in Settings; with nothing saved it is the
  -- final rice silos, rice silos and godown silos.
  SELECT rule.destination_types, rule.excluded_ids INTO v_kinds, v_excluded
  FROM public.transfer_destination_rules AS rule
  WHERE rule.source_type = 'sales';
  IF NOT FOUND THEN
    v_kinds := ARRAY['final_rice_silo', 'rice_silo', 'godown_silos'];
    v_excluded := '{}';
  END IF;
  IF NOT (v_source.type = ANY (COALESCE(v_kinds, '{}')))
     OR v_source.id = ANY (COALESCE(v_excluded, '{}')) THEN
    RAISE EXCEPTION 'Settings does not allow sales from %', v_source.name;
  END IF;

  SELECT COALESCE(SUM(COALESCE(NULLIF(lot->>'quantity', '')::numeric, 0)), 0)
  INTO v_total
  FROM jsonb_array_elements(_lots) AS lot;
  IF abs(v_total - _quantity_qtl) > 0.0005 THEN
    RAISE EXCEPTION 'Selected rice (%) does not equal the sale quantity (%)', v_total, _quantity_qtl;
  END IF;

  v_source_qty := COALESCE(v_source.quantity, (
    SELECT SUM(lot.quantity_qtl) FROM public.godown_lot_inventory AS lot WHERE lot.godown_id = _source_place_id
  ), 0);
  IF _quantity_qtl > v_source_qty + 0.0001 THEN
    RAISE EXCEPTION 'Only % is left in %', v_source_qty, v_source.name;
  END IF;
  IF _quantity_qtl > v_source_qty - public.storage_place_reserved(_source_place_id) + 0.0001 THEN
    RAISE EXCEPTION 'Only % ton is free in %; the rest is waiting for Transfer Complete',
      round(GREATEST(0, v_source_qty - public.storage_place_reserved(_source_place_id)), 3), v_source.name;
  END IF;

  INSERT INTO public.sales (
    sale_date, dispatch_type, customer_id, party_id, agency_id, product, quantity_qtl,
    rate, total_amount, truck_number, notes, source_place_id, source_place_name, created_by
  ) VALUES (
    _sale_date, _dispatch_type, _customer_id, _party_id, _agency_id, 'rice', _quantity_qtl,
    COALESCE(_rate, 0), COALESCE(_total_amount, 0), _truck_number, _notes,
    _source_place_id, v_source.name, auth.uid()
  )
  RETURNING id INTO v_sale_id;

  FOR v_lot IN SELECT value FROM jsonb_array_elements(_lots)
  LOOP
    v_qty := COALESCE(NULLIF(v_lot->>'quantity', '')::numeric, 0);
    IF v_qty <= 0 THEN
      RAISE EXCEPTION 'Each lot quantity must be positive';
    END IF;
    v_destination_id := NULLIF(v_lot->>'destination_id', '')::uuid;

    IF v_destination_id IS NOT NULL AND v_source.type = 'final_rice_silo' THEN
      SELECT remaining_qty_qtl INTO v_available
      FROM public.polishing_batch_destinations
      WHERE id = v_destination_id AND final_rice_silo_id = _source_place_id
      FOR UPDATE;
      IF NOT FOUND OR v_available + 0.0001 < v_qty THEN
        RAISE EXCEPTION 'That much of this batch is no longer in %', v_source.name;
      END IF;
      UPDATE public.polishing_batch_destinations
      SET remaining_qty_qtl = GREATEST(0, remaining_qty_qtl - v_qty)
      WHERE id = v_destination_id;
    ELSE
      INSERT INTO public.drying_events(
        paddy_silo_id, qty, status, created_at, unloaded_at, process, variety, rice_stage, sale_id
      ) VALUES (
        _source_place_id, v_qty, 'sold', v_event_at, v_event_at,
        NULLIF(trim(COALESCE(v_lot->>'process', '')), ''),
        NULLIF(trim(COALESCE(v_lot->>'variety', '')), ''),
        NULLIF(trim(COALESCE(v_lot->>'rice_stage', '')), ''), v_sale_id
      );
    END IF;
  END LOOP;

  IF v_source.type IN ('godown', 'godown_silos') THEN
    PERFORM public.take_from_godown_lots(_source_place_id, _quantity_qtl);
  END IF;

  UPDATE public.storage_places
  SET quantity = GREATEST(0, v_source_qty - _quantity_qtl),
      loading_process = CASE WHEN v_source_qty - _quantity_qtl <= 0.0001 THEN NULL ELSE loading_process END,
      loading_variety = CASE WHEN v_source_qty - _quantity_qtl <= 0.0001 THEN NULL ELSE loading_variety END
  WHERE id = _source_place_id;

  INSERT INTO public.storage_activity_events(
    physical_place_id, event_type, workflow_type, workflow_id, quantity, unit,
    source_place_id, event_at, metadata, created_by
  ) VALUES (
    _source_place_id, 'unloaded', 'storage_transfer', v_sale_id, _quantity_qtl, 'ton',
    _source_place_id, v_event_at, jsonb_build_object('sale_id', v_sale_id, 'sold', true), auth.uid()
  );

  RETURN v_sale_id;
END;
$function$;

-- Rice taken out of a final rice silo with no destination (out of stock): one step that
-- checks, records each lot leaving and lowers the stock together.
CREATE OR REPLACE FUNCTION public.take_stock_out_of_storage(p_source_id uuid, p_lots jsonb, p_remarks text DEFAULT NULL::text)
 RETURNS numeric
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_source public.storage_places;
  v_lot jsonb;
  v_qty numeric;
  v_total numeric := 0;
  v_reserved numeric;
  v_event_at timestamptz := now();
  v_event_id uuid;
  v_first_event_id uuid;
BEGIN
  IF NOT public.is_staff(auth.uid()) THEN
    RAISE EXCEPTION 'Only mill staff can move stock';
  END IF;
  IF jsonb_typeof(p_lots) IS DISTINCT FROM 'array' OR jsonb_array_length(p_lots) = 0 THEN
    RAISE EXCEPTION 'Nothing to take out';
  END IF;
  SELECT * INTO v_source FROM public.storage_places WHERE id = p_source_id FOR UPDATE;
  IF v_source.id IS NULL OR v_source.type <> 'final_rice_silo' THEN
    RAISE EXCEPTION 'Only a final rice silo can be taken out of stock without a destination';
  END IF;
  PERFORM public.assert_storage_locations_available(ARRAY[p_source_id]);

  SELECT COALESCE(SUM(GREATEST(COALESCE(NULLIF(lot->>'quantity', '')::numeric, 0), 0)), 0)
  INTO v_total FROM jsonb_array_elements(p_lots) AS lot;
  IF v_total <= 0 THEN
    RAISE EXCEPTION 'Quantity must be greater than zero';
  END IF;
  v_reserved := public.storage_place_reserved(p_source_id);
  IF v_total > COALESCE(v_source.quantity, 0) - v_reserved + 0.0001 THEN
    RAISE EXCEPTION 'Only % ton is free in %', round(GREATEST(0, COALESCE(v_source.quantity, 0) - v_reserved), 3), v_source.name;
  END IF;

  FOR v_lot IN SELECT value FROM jsonb_array_elements(p_lots)
  LOOP
    v_qty := COALESCE(NULLIF(v_lot->>'quantity', '')::numeric, 0);
    CONTINUE WHEN v_qty <= 0;
    INSERT INTO public.drying_events(
      paddy_silo_id, unload_silo_id, qty, status, created_at, unloaded_at,
      process, variety, process_done, issued_group_key,
      plant_batch_id, dried_plant_batch_id, cooked_plant_batch_id, paddy_issued_for_production_id,
      rice_stage
    ) VALUES (
      p_source_id, NULL, v_qty, 'unloaded', v_event_at, v_event_at,
      NULLIF(trim(COALESCE(v_lot->>'process', '')), ''),
      NULLIF(trim(COALESCE(v_lot->>'variety', '')), ''),
      NULLIF(trim(COALESCE(v_lot->>'process_done', '')), ''),
      NULLIF(trim(COALESCE(v_lot->>'batch_name', '')), ''),
      (SELECT batch.id FROM public.plant_batches AS batch WHERE batch.id = NULLIF(v_lot->>'plant_batch_id', '')::uuid),
      (SELECT batch.id FROM public.dried_plant_batches AS batch WHERE batch.id = NULLIF(v_lot->>'dried_plant_batch_id', '')::uuid),
      (SELECT batch.id FROM public.cooked_plant_batches AS batch WHERE batch.id = NULLIF(v_lot->>'cooked_plant_batch_id', '')::uuid),
      (SELECT issue.id FROM public.paddy_issued_for_production AS issue
        WHERE issue.id = NULLIF(v_lot->>'paddy_issued_for_production_id', '')::uuid),
      CASE WHEN v_lot->>'rice_stage' IN ('finished', 'unpolished') THEN v_lot->>'rice_stage' END
    )
    RETURNING id INTO v_event_id;
    v_first_event_id := COALESCE(v_first_event_id, v_event_id);
  END LOOP;

  UPDATE public.storage_places
  SET quantity = GREATEST(0, COALESCE(quantity, 0) - v_total),
      loading_process = CASE WHEN COALESCE(quantity, 0) - v_total <= 0.0001 THEN NULL ELSE loading_process END,
      loading_variety = CASE WHEN COALESCE(quantity, 0) - v_total <= 0.0001 THEN NULL ELSE loading_variety END,
      remarks = COALESCE(NULLIF(trim(COALESCE(p_remarks, '')), ''), remarks)
  WHERE id = p_source_id;

  INSERT INTO public.storage_activity_events(
    physical_place_id, event_type, workflow_type, workflow_id, quantity, unit,
    source_place_id, destination_place_id, event_at, metadata, created_by
  ) VALUES (
    p_source_id, 'unloaded', 'storage_transfer', v_first_event_id, v_total, 'ton',
    p_source_id, NULL, v_event_at,
    jsonb_strip_nulls(jsonb_build_object('destination_name', 'Out of stock',
      'remarks', NULLIF(trim(COALESCE(p_remarks, '')), ''))), auth.uid()
  );
  RETURN v_total;
END;
$function$;
REVOKE ALL ON FUNCTION public.take_stock_out_of_storage(uuid, jsonb, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.take_stock_out_of_storage(uuid, jsonb, text) TO authenticated, service_role;

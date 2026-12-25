-- One stage of a batch's history and the batches it was drawn from.
CREATE OR REPLACE FUNCTION public.batch_history_stage_node(p_batch_id uuid, p_depth integer, OUT o_stage jsonb, OUT o_sources uuid[])
 RETURNS record
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
DECLARE
  v_sources uuid[] := ARRAY[]::uuid[];
  v_source uuid;
  v_operation uuid;
  v_dried record;
  v_op record;
BEGIN
  o_sources := ARRAY[]::uuid[];
  IF p_batch_id IS NULL THEN
    RETURN;
  END IF;

  SELECT d.id, d.batch_number, d.process, d.variety, d.total_quantity, d.created_at
  INTO v_dried
  FROM public.dried_plant_batches AS d
  WHERE d.id = p_batch_id;

  IF FOUND THEN
    SELECT COALESCE(array_agg(DISTINCT COALESCE(s.plant_batch_id, s.dried_source_batch_id, s.cooked_plant_batch_id)), ARRAY[]::uuid[])
    INTO v_sources
    FROM public.dried_plant_batch_sources AS s
    WHERE s.dried_plant_batch_id = p_batch_id;

    o_stage := jsonb_build_object(
      'stage_id', v_dried.id,
      'kind', 'dry',
      'label', 'Drying Batch ' || v_dried.batch_number,
      'depth', p_depth,
      'process', v_dried.process,
      'variety', v_dried.variety,
      'quantity', v_dried.total_quantity,
      'started_at', COALESCE(
        (SELECT min(r.started_at) FROM public.dryer_runs AS r WHERE r.dried_plant_batch_id = p_batch_id),
        v_dried.created_at),
      'runs', COALESCE((
        SELECT jsonb_agg(jsonb_build_object(
          'run_number', r.run_number,
          'process_done', 'dry',
          'started_at', r.started_at,
          'ended_at', r.ended_at,
          'seconds', GREATEST(0, EXTRACT(EPOCH FROM (COALESCE(r.ended_at, now()) - r.started_at)))::bigint
        ) ORDER BY r.started_at)
        FROM public.dryer_runs AS r
        WHERE r.dried_plant_batch_id = p_batch_id AND r.started_at IS NOT NULL), '[]'::jsonb),
      'adjustments', COALESCE((
        SELECT jsonb_agg(jsonb_build_object(
          'id', t.id, 'direction', t.direction, 'reason', t.reason, 'quantity', t.quantity,
          'base_quantity', t.base_quantity, 'received_quantity', t.received_quantity, 'workflow', t.workflow_type,
          'source', (SELECT sp.name FROM public.storage_places AS sp WHERE sp.id = t.source_place_id),
          'destination', (SELECT sp.name FROM public.storage_places AS sp WHERE sp.id = t.destination_place_id),
          'created_at', t.applied_at
        ) ORDER BY t.applied_at, t.id)
        FROM public.transfer_adjustments AS t
        WHERE t.status = 'applied' AND (t.dried_plant_batch_id = p_batch_id
           OR t.plant_batch_id = ANY (
             SELECT s.plant_batch_id FROM public.dried_plant_batch_sources AS s
             WHERE s.dried_plant_batch_id = p_batch_id AND s.plant_batch_id IS NOT NULL)
           OR t.paddy_issued_for_production_id = ANY (
             SELECT a.source_issue_id FROM public.dried_plant_batch_sources AS s
             JOIN public.plant_batch_source_allocations AS a ON a.plant_batch_id = s.plant_batch_id
             WHERE s.dried_plant_batch_id = p_batch_id AND a.source_issue_id IS NOT NULL))), '[]'::jsonb),
      'analyses', COALESCE((
        SELECT jsonb_agg(jsonb_build_object(
          'id', a.id, 'stage', a.stage, 'broken', a.broken, 'rice', a.rice,
          'discolour_grain', a.discolour_grain, 'moisture', a.moisture, 'created_at', a.created_at
        ) ORDER BY a.created_at)
        FROM public.analysis_records AS a
        WHERE a.dried_plant_batch_id = p_batch_id
           OR a.plant_batch_id = ANY (
             SELECT s.plant_batch_id
             FROM public.dried_plant_batch_sources AS s
             WHERE s.dried_plant_batch_id = p_batch_id AND s.plant_batch_id IS NOT NULL)), '[]'::jsonb)
    );
  ELSIF EXISTS (SELECT 1 FROM public.plant_batches AS pb WHERE pb.id = p_batch_id) THEN
    -- A plant batch is a transfer, not a process: only what it was drawn from has history.
    SELECT COALESCE(array_agg(DISTINCT a.source_batch_id), ARRAY[]::uuid[])
    INTO v_sources
    FROM public.plant_batch_source_allocations AS a
    WHERE a.plant_batch_id = p_batch_id AND a.source_batch_id IS NOT NULL;
  ELSE
    SELECT c.cooker_operation_id INTO v_operation
    FROM public.cooked_plant_batches AS c WHERE c.id = p_batch_id;
    IF v_operation IS NULL THEN
      SELECT c.cooker_operation_id INTO v_operation
      FROM public.cooker_plant_batches AS c WHERE c.id = p_batch_id;
    END IF;
    IF v_operation IS NULL THEN
      SELECT o.id INTO v_operation FROM public.cooker_operations AS o WHERE o.id = p_batch_id;
    END IF;

    IF v_operation IS NOT NULL THEN
      SELECT o.id, o.batch_number, o.process, o.source_variety, o.quantity, o.created_at
      INTO v_op
      FROM public.cooker_operations AS o
      WHERE o.id = v_operation;

      SELECT COALESCE(array_agg(DISTINCT COALESCE(s.plant_batch_id, s.dried_plant_batch_id)), ARRAY[]::uuid[])
      INTO v_sources
      FROM public.cooker_operation_sources AS s
      WHERE s.cooker_operation_id = v_operation
        AND COALESCE(s.plant_batch_id, s.dried_plant_batch_id) IS NOT NULL;

      o_stage := jsonb_build_object(
        'stage_id', v_op.id,
        'kind', 'cook',
        'label', CASE WHEN (SELECT sp.type FROM public.storage_places AS sp
                            JOIN public.cooker_operations AS co ON co.cooker_id = sp.id
                            WHERE co.id = v_operation) = 'boiler'
                      THEN 'Boiling Batch ' ELSE 'Cooking Batch ' END || COALESCE(
          (SELECT cpb.batch_number FROM public.cooker_plant_batches AS cpb
           WHERE cpb.cooker_operation_id = v_operation ORDER BY cpb.created_at LIMIT 1),
          v_op.batch_number)::text,
        'depth', p_depth,
        'process', v_op.process,
        'variety', v_op.source_variety,
        'quantity', v_op.quantity,
        'started_at', COALESCE(
          (SELECT min(r.started_at) FROM public.cooker_runs AS r WHERE r.cooker_operation_id = v_operation),
          v_op.created_at),
        'runs', COALESCE((
          SELECT jsonb_agg(jsonb_build_object(
            'run_number', r.run_number,
            'process_done', CASE WHEN r.process_done = 'boiled' THEN 'boil' ELSE 'steam' END,
            'started_at', r.started_at,
            'ended_at', r.ended_at,
            'seconds', GREATEST(0, EXTRACT(EPOCH FROM (COALESCE(r.ended_at, now()) - r.started_at)))::bigint
          ) ORDER BY r.started_at)
          FROM public.cooker_runs AS r
          WHERE r.cooker_operation_id = v_operation AND r.started_at IS NOT NULL), '[]'::jsonb),
        'adjustments', COALESCE((
          SELECT jsonb_agg(jsonb_build_object(
            'id', t.id, 'direction', t.direction, 'reason', t.reason, 'quantity', t.quantity,
            'base_quantity', t.base_quantity, 'received_quantity', t.received_quantity, 'workflow', t.workflow_type,
            'source', (SELECT sp.name FROM public.storage_places AS sp WHERE sp.id = t.source_place_id),
            'destination', (SELECT sp.name FROM public.storage_places AS sp WHERE sp.id = t.destination_place_id),
            'created_at', t.applied_at
          ) ORDER BY t.applied_at, t.id)
          FROM public.transfer_adjustments AS t
          WHERE t.status = 'applied' AND (t.cooker_operation_id = v_operation
             OR t.plant_batch_id = ANY (
               SELECT s.plant_batch_id FROM public.cooker_operation_sources AS s
               WHERE s.cooker_operation_id = v_operation AND s.plant_batch_id IS NOT NULL)
             OR t.paddy_issued_for_production_id = ANY (
               SELECT a.source_issue_id FROM public.cooker_operation_sources AS s
               JOIN public.plant_batch_source_allocations AS a ON a.plant_batch_id = s.plant_batch_id
               WHERE s.cooker_operation_id = v_operation AND a.source_issue_id IS NOT NULL))), '[]'::jsonb),
        'analyses', COALESCE((
          SELECT jsonb_agg(jsonb_build_object(
            'id', a.id, 'stage', a.stage, 'broken', a.broken, 'rice', a.rice,
            'discolour_grain', a.discolour_grain, 'moisture', a.moisture, 'created_at', a.created_at
          ) ORDER BY a.created_at)
          FROM public.cooker_analysis_records AS a
          WHERE a.cooker_operation_id = v_operation
             OR a.cooked_plant_batch_id = ANY (
               SELECT c.id FROM public.cooked_plant_batches AS c WHERE c.cooker_operation_id = v_operation)
             OR a.cooker_plant_batch_id = ANY (
               SELECT c.id FROM public.cooker_plant_batches AS c WHERE c.cooker_operation_id = v_operation)
             -- Analysis taken before cooking is filed under the plant batch that was sent to the cooker.
             OR a.pending_load_key = ANY (
               SELECT 'plant-batch:' || s.plant_batch_id::text
               FROM public.cooker_operation_sources AS s
               WHERE s.cooker_operation_id = v_operation AND s.plant_batch_id IS NOT NULL)), '[]'::jsonb)
      );
    END IF;
  END IF;

  o_sources := COALESCE(v_sources, ARRAY[]::uuid[]);
END;
$function$;

-- Walks the whole lineage, however long, visiting every batch once.
CREATE OR REPLACE FUNCTION public.batch_history_stages(p_batch_id uuid, p_depth integer DEFAULT 0)
 RETURNS SETOF jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
DECLARE
  v_frontier uuid[];
  v_next uuid[];
  v_seen uuid[];
  v_depth integer := COALESCE(p_depth, 0);
  v_id uuid;
  v_source uuid;
  v_node record;
BEGIN
  IF p_batch_id IS NULL THEN
    RETURN;
  END IF;
  v_frontier := ARRAY[p_batch_id];
  v_seen := ARRAY[p_batch_id];

  WHILE COALESCE(cardinality(v_frontier), 0) > 0
  LOOP
    v_next := ARRAY[]::uuid[];
    FOREACH v_id IN ARRAY v_frontier
    LOOP
      SELECT n.o_stage, n.o_sources INTO v_node
      FROM public.batch_history_stage_node(v_id, v_depth) AS n;
      IF v_node.o_stage IS NOT NULL THEN
        RETURN NEXT v_node.o_stage;
      END IF;
      FOREACH v_source IN ARRAY COALESCE(v_node.o_sources, ARRAY[]::uuid[])
      LOOP
        CONTINUE WHEN v_source IS NULL OR v_source = ANY (v_seen);
        v_seen := v_seen || v_source;
        v_next := v_next || v_source;
      END LOOP;
    END LOOP;
    v_frontier := v_next;
    v_depth := v_depth + 1;
  END LOOP;
END;
$function$;

-- The ids one batch is known by and the batches it was drawn from.
CREATE OR REPLACE FUNCTION public.batch_lineage_node(p_batch_id uuid, OUT o_ids uuid[], OUT o_sources uuid[])
 RETURNS record
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
DECLARE
  v_ids uuid[] := ARRAY[]::uuid[];
  v_sources uuid[] := ARRAY[]::uuid[];
  v_issues uuid[] := ARRAY[]::uuid[];
  v_source uuid;
  v_operation uuid;
BEGIN
  o_ids := ARRAY[]::uuid[];
  o_sources := ARRAY[]::uuid[];
  IF p_batch_id IS NULL THEN
    RETURN;
  END IF;
  v_ids := ARRAY[p_batch_id];

  IF EXISTS (SELECT 1 FROM public.dried_plant_batches AS d WHERE d.id = p_batch_id) THEN
    SELECT COALESCE(array_agg(DISTINCT COALESCE(s.plant_batch_id, s.dried_source_batch_id, s.cooked_plant_batch_id)), ARRAY[]::uuid[])
    INTO v_sources
    FROM public.dried_plant_batch_sources AS s
    WHERE s.dried_plant_batch_id = p_batch_id;
  ELSIF EXISTS (SELECT 1 FROM public.plant_batches AS pb WHERE pb.id = p_batch_id) THEN
    SELECT
      COALESCE(array_agg(DISTINCT a.source_batch_id)
        FILTER (WHERE a.source_batch_id IS NOT NULL AND a.source_issue_id IS NULL), ARRAY[]::uuid[]),
      COALESCE(array_agg(DISTINCT a.source_issue_id)
        FILTER (WHERE a.source_issue_id IS NOT NULL), ARRAY[]::uuid[])
    INTO v_sources, v_issues
    FROM public.plant_batch_source_allocations AS a
    WHERE a.plant_batch_id = p_batch_id;
    v_ids := v_ids || v_issues;
  ELSE
    SELECT c.cooker_operation_id INTO v_operation
    FROM public.cooked_plant_batches AS c WHERE c.id = p_batch_id;
    IF v_operation IS NULL THEN
      SELECT c.cooker_operation_id INTO v_operation
      FROM public.cooker_plant_batches AS c WHERE c.id = p_batch_id;
    END IF;
    IF v_operation IS NULL THEN
      SELECT o.id INTO v_operation FROM public.cooker_operations AS o WHERE o.id = p_batch_id;
    END IF;
    IF v_operation IS NOT NULL THEN
      -- One cooker load is known by its own id and by the ids of its cooking batches.
      v_ids := v_ids || v_operation
        || COALESCE((SELECT array_agg(c.id) FROM public.cooked_plant_batches AS c WHERE c.cooker_operation_id = v_operation), ARRAY[]::uuid[])
        || COALESCE((SELECT array_agg(c.id) FROM public.cooker_plant_batches AS c WHERE c.cooker_operation_id = v_operation), ARRAY[]::uuid[])
        -- The input batches issued straight into this load.
        || COALESCE((SELECT array_agg(DISTINCT s.paddy_issued_for_production_id)
             FROM public.cooker_operation_sources AS s
             WHERE s.cooker_operation_id = v_operation AND s.paddy_issued_for_production_id IS NOT NULL), ARRAY[]::uuid[])
        || COALESCE((SELECT array_agg(o.paddy_issued_for_production_id)
             FROM public.cooker_operations AS o
             WHERE o.id = v_operation AND o.paddy_issued_for_production_id IS NOT NULL), ARRAY[]::uuid[]);
      SELECT COALESCE(array_agg(DISTINCT COALESCE(s.plant_batch_id, s.dried_plant_batch_id)), ARRAY[]::uuid[])
      INTO v_sources
      FROM public.cooker_operation_sources AS s
      WHERE s.cooker_operation_id = v_operation
        AND COALESCE(s.plant_batch_id, s.dried_plant_batch_id) IS NOT NULL;
    END IF;
  END IF;

  o_ids := v_ids;
  o_sources := COALESCE(v_sources, ARRAY[]::uuid[]);
END;
$function$;

CREATE OR REPLACE FUNCTION public.batch_lineage_ids(p_batch_id uuid, p_depth integer DEFAULT 0)
 RETURNS uuid[]
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
DECLARE
  v_ids uuid[] := ARRAY[]::uuid[];
  v_frontier uuid[];
  v_next uuid[];
  v_seen uuid[];
  v_id uuid;
  v_source uuid;
  v_node record;
BEGIN
  IF p_batch_id IS NULL THEN
    RETURN v_ids;
  END IF;
  v_frontier := ARRAY[p_batch_id];
  v_seen := ARRAY[p_batch_id];

  WHILE COALESCE(cardinality(v_frontier), 0) > 0
  LOOP
    v_next := ARRAY[]::uuid[];
    FOREACH v_id IN ARRAY v_frontier
    LOOP
      SELECT n.o_ids, n.o_sources INTO v_node FROM public.batch_lineage_node(v_id) AS n;
      v_ids := v_ids || COALESCE(v_node.o_ids, ARRAY[]::uuid[]);
      FOREACH v_source IN ARRAY COALESCE(v_node.o_sources, ARRAY[]::uuid[])
      LOOP
        CONTINUE WHEN v_source IS NULL OR v_source = ANY (v_seen) OR v_source = ANY (v_ids);
        v_seen := v_seen || v_source;
        v_next := v_next || v_source;
      END LOOP;
    END LOOP;
    v_frontier := v_next;
  END LOOP;

  RETURN ARRAY(SELECT DISTINCT x FROM unnest(v_ids) AS x WHERE x IS NOT NULL);
END;
$function$;

-- The time one batch itself spent drying, boiling and steaming, and the batches it was drawn from.
CREATE OR REPLACE FUNCTION public.batch_process_node(p_batch_id uuid, OUT o_dry bigint, OUT o_boil bigint, OUT o_steam bigint, OUT o_sources uuid[])
 RETURNS record
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
#variable_conflict use_column
DECLARE
  v_dry bigint := 0;
  v_boil bigint := 0;
  v_steam bigint := 0;
  v_child_dry bigint := 0;
  v_child_boil bigint := 0;
  v_child_steam bigint := 0;
  v_child record;
  v_source uuid;
  v_sources uuid[] := ARRAY[]::uuid[];
  v_operation uuid;
BEGIN
  o_dry := 0; o_boil := 0; o_steam := 0;
  o_sources := ARRAY[]::uuid[];
  IF p_batch_id IS NULL THEN
    RETURN;
  END IF;

  IF EXISTS (SELECT 1 FROM public.dried_plant_batches AS d WHERE d.id = p_batch_id) THEN
    SELECT COALESCE(SUM(GREATEST(0, EXTRACT(EPOCH FROM (COALESCE(r.ended_at, now()) - r.started_at)))::bigint), 0)::bigint
    INTO v_dry
    FROM public.dryer_runs AS r
    WHERE r.dried_plant_batch_id = p_batch_id AND r.started_at IS NOT NULL;

    SELECT COALESCE(array_agg(DISTINCT COALESCE(s.plant_batch_id, s.dried_source_batch_id, s.cooked_plant_batch_id)), ARRAY[]::uuid[])
    INTO v_sources
    FROM public.dried_plant_batch_sources AS s
    WHERE s.dried_plant_batch_id = p_batch_id;
  ELSIF EXISTS (SELECT 1 FROM public.plant_batches AS pb WHERE pb.id = p_batch_id) THEN
    SELECT COALESCE(array_agg(DISTINCT a.source_batch_id), ARRAY[]::uuid[])
    INTO v_sources
    FROM public.plant_batch_source_allocations AS a
    WHERE a.plant_batch_id = p_batch_id AND a.source_batch_id IS NOT NULL;
  ELSE
    SELECT c.cooker_operation_id INTO v_operation
    FROM public.cooked_plant_batches AS c WHERE c.id = p_batch_id;
    IF v_operation IS NULL THEN
      SELECT c.cooker_operation_id INTO v_operation
      FROM public.cooker_plant_batches AS c WHERE c.id = p_batch_id;
    END IF;
    IF v_operation IS NULL THEN
      SELECT o.id INTO v_operation FROM public.cooker_operations AS o WHERE o.id = p_batch_id;
    END IF;
    IF v_operation IS NOT NULL THEN
      SELECT
        COALESCE(SUM(GREATEST(0, EXTRACT(EPOCH FROM (COALESCE(r.ended_at, now()) - r.started_at)))::bigint)
          FILTER (WHERE r.process_done = 'boiled'), 0)::bigint,
        COALESCE(SUM(GREATEST(0, EXTRACT(EPOCH FROM (COALESCE(r.ended_at, now()) - r.started_at)))::bigint)
          FILTER (WHERE r.process_done IS DISTINCT FROM 'boiled'), 0)::bigint
      INTO v_boil, v_steam
      FROM public.cooker_runs AS r
      WHERE r.cooker_operation_id = v_operation AND r.started_at IS NOT NULL;

      SELECT COALESCE(array_agg(DISTINCT COALESCE(s.plant_batch_id, s.dried_plant_batch_id)), ARRAY[]::uuid[])
      INTO v_sources
      FROM public.cooker_operation_sources AS s
      WHERE s.cooker_operation_id = v_operation
        AND COALESCE(s.plant_batch_id, s.dried_plant_batch_id) IS NOT NULL;
    END IF;
  END IF;

  o_dry := COALESCE(v_dry, 0); o_boil := COALESCE(v_boil, 0); o_steam := COALESCE(v_steam, 0);
  o_sources := COALESCE(v_sources, ARRAY[]::uuid[]);
END;
$function$;

CREATE OR REPLACE FUNCTION public.batch_process_seconds(p_batch_id uuid, p_depth integer DEFAULT 0)
 RETURNS TABLE(dry_seconds bigint, boil_seconds bigint, steam_seconds bigint)
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
#variable_conflict use_column
DECLARE
  v_nodes jsonb := '{}'::jsonb;   -- batch id -> own times and sources
  v_totals jsonb := '{}'::jsonb;  -- batch id -> [dry, boil, steam] including everything before it
  v_frontier uuid[];
  v_next uuid[];
  v_seen uuid[];
  v_id uuid;
  v_source uuid;
  v_node record;
  v_entry record;
  v_child record;
  v_new jsonb;
  v_changed boolean;
  v_round integer := 0;
BEGIN
  IF p_batch_id IS NULL THEN
    RETURN QUERY SELECT 0::bigint, 0::bigint, 0::bigint;
    RETURN;
  END IF;
  v_frontier := ARRAY[p_batch_id];
  v_seen := ARRAY[p_batch_id];

  -- Read every batch in the lineage once.
  WHILE COALESCE(cardinality(v_frontier), 0) > 0
  LOOP
    v_next := ARRAY[]::uuid[];
    FOREACH v_id IN ARRAY v_frontier
    LOOP
      SELECT n.o_dry, n.o_boil, n.o_steam, n.o_sources INTO v_node
      FROM public.batch_process_node(v_id) AS n;
      v_nodes := v_nodes || jsonb_build_object(v_id::text, jsonb_build_object(
        'own', jsonb_build_array(v_node.o_dry, v_node.o_boil, v_node.o_steam),
        'src', to_jsonb(COALESCE(v_node.o_sources, ARRAY[]::uuid[]))));
      v_totals := v_totals || jsonb_build_object(v_id::text,
        jsonb_build_array(v_node.o_dry, v_node.o_boil, v_node.o_steam));
      FOREACH v_source IN ARRAY COALESCE(v_node.o_sources, ARRAY[]::uuid[])
      LOOP
        CONTINUE WHEN v_source IS NULL OR v_source = ANY (v_seen);
        v_seen := v_seen || v_source;
        v_next := v_next || v_source;
      END LOOP;
    END LOOP;
    v_frontier := v_next;
  END LOOP;

  -- A batch's time is its own plus the longest of what it was drawn from:
  -- sources that were merged ran side by side, so the longest one counts.
  LOOP
    v_round := v_round + 1;
    v_changed := false;
    FOR v_entry IN SELECT e.key AS id, e.value AS node FROM jsonb_each(v_nodes) AS e
    LOOP
      SELECT
        COALESCE(max((v_totals -> src.id ->> 0)::bigint), 0) AS dry,
        COALESCE(max((v_totals -> src.id ->> 1)::bigint), 0) AS boil,
        COALESCE(max((v_totals -> src.id ->> 2)::bigint), 0) AS steam
      INTO v_child
      FROM jsonb_array_elements_text(v_entry.node -> 'src') AS src(id)
      WHERE src.id <> v_entry.id AND v_totals ? src.id;

      v_new := jsonb_build_array(
        (v_entry.node -> 'own' ->> 0)::bigint + v_child.dry,
        (v_entry.node -> 'own' ->> 1)::bigint + v_child.boil,
        (v_entry.node -> 'own' ->> 2)::bigint + v_child.steam);
      IF v_new IS DISTINCT FROM (v_totals -> v_entry.id) THEN
        v_totals := jsonb_set(v_totals, ARRAY[v_entry.id], v_new);
        v_changed := true;
      END IF;
    END LOOP;
    -- Settles in as many rounds as the lineage is long; the cap only guards against a loop in the records.
    EXIT WHEN NOT v_changed OR v_round > cardinality(v_seen);
  END LOOP;

  RETURN QUERY SELECT
    (v_totals -> p_batch_id::text ->> 0)::bigint,
    (v_totals -> p_batch_id::text ->> 1)::bigint,
    (v_totals -> p_batch_id::text ->> 2)::bigint;
END;
$function$;

REVOKE ALL ON FUNCTION public.batch_history_stage_node(uuid, integer) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.batch_lineage_node(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.batch_process_node(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.batch_history_stage_node(uuid, integer) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.batch_lineage_node(uuid) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.batch_process_node(uuid) TO authenticated, service_role;
-- The stage walk was the only one of these open to signed-out callers; history is for signed-in staff.
REVOKE ALL ON FUNCTION public.batch_history_stages(uuid, integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.batch_history_stages(uuid, integer) TO authenticated, service_role;


-- ===== 01b_schema.sql =====
SET LOCAL check_function_bodies = false;
--
-- Name: write_transaction_audit(text, uuid, text, text, text, jsonb, jsonb); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.write_transaction_audit(p_record_type text, p_record_id uuid, p_action text, p_entity text, p_summary text, p_old_values jsonb DEFAULT NULL::jsonb, p_new_values jsonb DEFAULT NULL::jsonb) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
DECLARE
  v_user_id UUID;
  v_user_email TEXT;
  v_user_roles TEXT[];
BEGIN
  v_user_id := auth.uid();
  SELECT email INTO v_user_email FROM public.profiles WHERE id = v_user_id;
  SELECT ARRAY_AGG(role) INTO v_user_roles FROM auth.user_roles WHERE user_id = v_user_id;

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
$$;




--
-- Name: active_unload_batches; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.active_unload_batches (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    dried_plant_batch_id uuid NOT NULL,
    dryer_id uuid NOT NULL,
    status text DEFAULT 'transfer_pending'::text NOT NULL,
    unload_quantity numeric(12,3) DEFAULT 0 NOT NULL,
    started_at timestamp with time zone DEFAULT now() NOT NULL,
    completed_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT active_unload_batches_status_check CHECK ((status = ANY (ARRAY['transfer_pending'::text, 'completed'::text])))
);


--
-- Name: active_unload_destinations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.active_unload_destinations (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    active_unload_batch_id uuid NOT NULL,
    target_silo_id uuid NOT NULL,
    quantity numeric(12,3) DEFAULT 0 NOT NULL,
    lot_number text,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: analysis_records; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.analysis_records (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    drying_session_id text,
    stage text NOT NULL,
    broken numeric,
    rice numeric,
    remaining numeric,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    created_by uuid,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_by uuid,
    moisture numeric,
    discolour_grain numeric,
    plant_batch_id uuid,
    dried_plant_batch_id uuid,
    analysis_scope text DEFAULT 'individual'::text NOT NULL,
    analysis_group_key text,
    pending_load_key text,
    processing_load_id uuid,
    output_batch_id uuid,
    CONSTRAINT analysis_records_scope_check CHECK ((analysis_scope = ANY (ARRAY['individual'::text, 'combined'::text]))),
    CONSTRAINT check_broken CHECK (((broken IS NULL) OR ((broken >= (0)::numeric) AND (broken <= (100)::numeric)))),
    CONSTRAINT check_discolour_grain CHECK (((discolour_grain IS NULL) OR ((discolour_grain >= (0)::numeric) AND (discolour_grain <= (100)::numeric)))),
    CONSTRAINT check_moisture CHECK (((moisture IS NULL) OR ((moisture >= (0)::numeric) AND (moisture <= (100)::numeric)))),
    CONSTRAINT check_remaining CHECK (((remaining IS NULL) OR ((remaining >= (0)::numeric) AND (remaining <= (100)::numeric)))),
    CONSTRAINT check_rice CHECK (((rice IS NULL) OR ((rice >= (0)::numeric) AND (rice <= (100)::numeric)))),
    CONSTRAINT check_stage CHECK ((stage = ANY (ARRAY['before'::text, 'during'::text, 'after'::text])))
);


--
-- Name: batch_audit_log; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.batch_audit_log (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    batch_id uuid,
    actor_id uuid,
    actor_email text,
    actor_roles text,
    action text NOT NULL,
    entity text NOT NULL,
    summary text,
    details jsonb,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: paddy_batches; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.paddy_batches (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    batch_number text NOT NULL,
    owner_type public.owner_type NOT NULL,
    owner_name text NOT NULL,
    govt_agency_id uuid,
    variety text,
    net_quantity_qtl numeric(12,3) NOT NULL,
    remaining_qtl numeric(12,3) NOT NULL,
    moisture_pct numeric(5,2),
    storage_choice public.storage_choice NOT NULL,
    location text,
    status public.batch_status DEFAULT 'available'::public.batch_status NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    storage_image_url text,
    production_request_date timestamp without time zone,
    production_request_by uuid,
    production_request_quantity numeric,
    owner_party_id uuid,
    production_request_remaining numeric(12,3) DEFAULT 0 NOT NULL,
    total_issued_qty numeric(12,3) DEFAULT 0 NOT NULL,
    total_used_qty numeric(12,3) DEFAULT 0 NOT NULL,
    deduction_pct numeric(5,2) DEFAULT 0,
    process text,
    bag_size text
);


--
-- Name: COLUMN paddy_batches.net_quantity_qtl; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.paddy_batches.net_quantity_qtl IS 'Net quantity in QUINTALS (1 quintal = 100 kg)';


--
-- Name: COLUMN paddy_batches.remaining_qtl; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.paddy_batches.remaining_qtl IS 'Remaining in QUINTALS (1 quintal = 100 kg)';


--
-- Name: procurements; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.procurements (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    batch_id uuid NOT NULL,
    supplier_id uuid NOT NULL,
    purchase_rate numeric(12,2) NOT NULL,
    total_amount numeric(14,2) NOT NULL,
    payment_mode public.payment_mode NOT NULL,
    due_date date,
    notes text,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: supplier_payments; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.supplier_payments (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    supplier_id uuid NOT NULL,
    payment_date date DEFAULT CURRENT_DATE NOT NULL,
    amount numeric(14,2) NOT NULL,
    payment_mode public.payment_mode NOT NULL,
    reference text,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    batch_id uuid
);


--
-- Name: suppliers; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.suppliers (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    name text NOT NULL,
    phone text,
    address text,
    gstin text,
    outstanding numeric(14,2) DEFAULT 0 NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: batch_payables; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.batch_payables WITH (security_invoker='on') AS
 SELECT b.id AS batch_id,
    b.batch_number,
    b.owner_name,
    b.owner_type,
    b.variety,
    b.net_quantity_qtl,
    b.created_at AS batch_date,
    pr.supplier_id,
    s.name AS supplier_name,
    pr.purchase_rate,
    pr.total_amount,
    pr.payment_mode,
    pr.due_date,
    pr.created_at AS procurement_date,
    COALESCE(p.paid, (0)::numeric) AS paid_amount,
        CASE
            WHEN (pr.id IS NULL) THEN NULL::numeric
            ELSE (pr.total_amount - COALESCE(p.paid, (0)::numeric))
        END AS outstanding,
    (pr.id IS NULL) AS procurement_pending
   FROM (((public.paddy_batches b
     LEFT JOIN public.procurements pr ON ((pr.batch_id = b.id)))
     LEFT JOIN public.suppliers s ON ((s.id = pr.supplier_id)))
     LEFT JOIN ( SELECT supplier_payments.batch_id,
            sum(supplier_payments.amount) AS paid
           FROM public.supplier_payments
          WHERE (supplier_payments.batch_id IS NOT NULL)
          GROUP BY supplier_payments.batch_id) p ON ((p.batch_id = b.id)))
  WHERE (b.owner_type = 'private'::public.owner_type);


--
-- Name: collections; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.collections (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    customer_id uuid NOT NULL,
    receipt_date date DEFAULT CURRENT_DATE NOT NULL,
    amount numeric(14,2) NOT NULL,
    payment_mode public.payment_mode NOT NULL,
    reference text,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    batch_id uuid,
    collection_category public.collection_category DEFAULT 'rice_sale'::public.collection_category NOT NULL,
    party_id uuid,
    updated_at timestamp with time zone DEFAULT now(),
    notes text
);


--
-- Name: customers; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.customers (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    name text NOT NULL,
    phone text,
    address text,
    gstin text,
    outstanding numeric(14,2) DEFAULT 0 NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    party_category public.party_category DEFAULT 'customer'::public.party_category
);


--
-- Name: sales; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.sales (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    sale_date date DEFAULT CURRENT_DATE NOT NULL,
    dispatch_type public.dispatch_type NOT NULL,
    customer_id uuid,
    agency_id uuid,
    product public.product_type NOT NULL,
    quantity_qtl numeric(12,3) NOT NULL,
    rate numeric(12,2) DEFAULT 0 NOT NULL,
    total_amount numeric(14,2) DEFAULT 0 NOT NULL,
    truck_number text,
    notes text,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    batch_id uuid,
    party_id uuid,
    updated_at timestamp with time zone DEFAULT now()
);


--
-- Name: batch_receivables; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.batch_receivables WITH (security_invoker='on') AS
 SELECT b.id AS batch_id,
    b.batch_number,
    b.owner_name,
    b.variety,
    sl.customer_id,
    c.name AS customer_name,
    COALESCE(sum(sl.total_amount), (0)::numeric) AS sold_amount,
    COALESCE(max(col.collected), (0)::numeric) AS collected_amount,
        CASE
            WHEN (count(sl.id) = 0) THEN NULL::numeric
            ELSE (COALESCE(sum(sl.total_amount), (0)::numeric) - COALESCE(max(col.collected), (0)::numeric))
        END AS outstanding,
    max(sl.sale_date) AS last_sale_date,
    (count(sl.id) = 0) AS sale_pending
   FROM (((public.paddy_batches b
     LEFT JOIN public.sales sl ON (((sl.batch_id = b.id) AND (sl.dispatch_type = 'sale'::public.dispatch_type) AND (sl.customer_id IS NOT NULL))))
     LEFT JOIN public.customers c ON ((c.id = sl.customer_id)))
     LEFT JOIN ( SELECT collections.batch_id,
            collections.customer_id,
            sum(collections.amount) AS collected
           FROM public.collections
          WHERE (collections.batch_id IS NOT NULL)
          GROUP BY collections.batch_id, collections.customer_id) col ON (((col.batch_id = b.id) AND (col.customer_id = sl.customer_id))))
  GROUP BY b.id, b.batch_number, b.owner_name, b.variety, sl.customer_id, c.name;


--
-- Name: batch_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.batch_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: expenses; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.expenses (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    expense_date date DEFAULT CURRENT_DATE NOT NULL,
    category public.expense_category DEFAULT 'labour'::public.expense_category NOT NULL,
    amount numeric(14,2) NOT NULL,
    payment_mode public.payment_mode NOT NULL,
    notes text,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    party_id uuid,
    updated_at timestamp with time zone DEFAULT now(),
    batch_id uuid
);


--
-- Name: loans; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.loans (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    loan_date date DEFAULT CURRENT_DATE NOT NULL,
    party_type public.loan_party_type NOT NULL,
    party_id uuid,
    party_name text NOT NULL,
    amount numeric(14,2) NOT NULL,
    interest_rate numeric(6,2) DEFAULT 0 NOT NULL,
    payment_mode public.payment_mode NOT NULL,
    notes text,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now()
);


--
-- Name: mill_settings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.mill_settings (
    id integer DEFAULT 1 NOT NULL,
    opening_balances_set boolean DEFAULT false NOT NULL,
    opening_cash numeric(14,2) DEFAULT 0 NOT NULL,
    opening_bank numeric(14,2) DEFAULT 0 NOT NULL,
    set_at timestamp with time zone,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT mill_settings_singleton CHECK ((id = 1))
);


--
-- Name: cash_movements; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.cash_movements AS
 SELECT collections.receipt_date AS dt,
    'in'::text AS direction,
    collections.amount,
    collections.payment_mode,
    'Collection'::text AS source
   FROM public.collections
UNION ALL
 SELECT supplier_payments.payment_date AS dt,
    'out'::text AS direction,
    supplier_payments.amount,
    supplier_payments.payment_mode,
    'Supplier Payment'::text AS source
   FROM public.supplier_payments
UNION ALL
 SELECT expenses.expense_date AS dt,
    'out'::text AS direction,
    expenses.amount,
    expenses.payment_mode,
    'Expense'::text AS source
   FROM public.expenses
UNION ALL
 SELECT (procurements.created_at)::date AS dt,
    'out'::text AS direction,
    procurements.total_amount AS amount,
    procurements.payment_mode,
    'Procurement'::text AS source
   FROM public.procurements
  WHERE (procurements.payment_mode <> 'credit'::public.payment_mode)
UNION ALL
 SELECT loans.loan_date AS dt,
        CASE
            WHEN (loans.party_type = 'borrower'::public.loan_party_type) THEN 'in'::text
            ELSE 'out'::text
        END AS direction,
    loans.amount,
    loans.payment_mode,
        CASE
            WHEN (loans.party_type = 'borrower'::public.loan_party_type) THEN 'Loan Borrowed'::text
            ELSE 'Loan Lent'::text
        END AS source
   FROM public.loans
UNION ALL
 SELECT COALESCE((ms.set_at)::date, CURRENT_DATE) AS dt,
    'in'::text AS direction,
    ms.opening_cash AS amount,
    'cash'::public.payment_mode AS payment_mode,
    'Opening Balance'::text AS source
   FROM public.mill_settings ms
  WHERE (ms.opening_cash > (0)::numeric)
UNION ALL
 SELECT COALESCE((ms.set_at)::date, CURRENT_DATE) AS dt,
    'in'::text AS direction,
    ms.opening_bank AS amount,
    'bank'::public.payment_mode AS payment_mode,
    'Opening Balance'::text AS source
   FROM public.mill_settings ms
  WHERE (ms.opening_bank > (0)::numeric);


--
-- Name: cooked_plant_batch_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.cooked_plant_batch_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: cooked_plant_batch_sources; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.cooked_plant_batch_sources (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    cooked_plant_batch_id uuid NOT NULL,
    source_paddy_silo_id uuid NOT NULL,
    paddy_batch_id uuid,
    plant_batch_id uuid,
    dried_plant_batch_id uuid,
    quantity numeric(12,3) NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT cooked_plant_batch_sources_one_batch_check CHECK ((((
CASE
    WHEN (paddy_batch_id IS NULL) THEN 0
    ELSE 1
END +
CASE
    WHEN (plant_batch_id IS NULL) THEN 0
    ELSE 1
END) +
CASE
    WHEN (dried_plant_batch_id IS NULL) THEN 0
    ELSE 1
END) = 1)),
    CONSTRAINT cooked_plant_batch_sources_quantity_check CHECK ((quantity > (0)::numeric))
);


--
-- Name: cooked_plant_batches; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.cooked_plant_batches (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    cooker_operation_id uuid NOT NULL,
    paddy_batch_id uuid,
    batch_number integer NOT NULL,
    total_quantity numeric(12,3) NOT NULL,
    unloaded_quantity numeric(12,3) DEFAULT 0 NOT NULL,
    remaining_quantity numeric(12,3) NOT NULL,
    process text NOT NULL,
    variety text NOT NULL,
    status text DEFAULT 'active'::text NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    process_done text,
    dried_plant_batch_id uuid,
    cooker_plant_batch_id uuid,
    source_load_id uuid,
    lifecycle_version text DEFAULT 'clean_v1'::text,
    CONSTRAINT cooked_plant_batches_remaining_quantity_check CHECK ((remaining_quantity >= (0)::numeric)),
    CONSTRAINT cooked_plant_batches_status_check CHECK ((status = ANY (ARRAY['active'::text, 'unloaded'::text]))),
    CONSTRAINT cooked_plant_batches_total_quantity_check CHECK ((total_quantity > (0)::numeric)),
    CONSTRAINT cooked_plant_batches_unloaded_quantity_check CHECK ((unloaded_quantity >= (0)::numeric))
);


--
-- Name: cooker_analysis_records; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.cooker_analysis_records (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    cooked_plant_batch_id uuid,
    stage text NOT NULL,
    broken numeric,
    rice numeric,
    remaining numeric,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    created_by uuid,
    discolour_grain numeric,
    moisture numeric,
    cooker_plant_batch_id uuid,
    analysis_scope text DEFAULT 'individual'::text NOT NULL,
    pending_load_key text,
    processing_load_id uuid,
    output_batch_id uuid,
    cooker_operation_id uuid,
    CONSTRAINT cooker_analysis_records_analysis_scope_check CHECK ((analysis_scope = ANY (ARRAY['individual'::text, 'combined'::text]))),
    CONSTRAINT cooker_analysis_records_broken_check CHECK (((broken IS NULL) OR ((broken >= (0)::numeric) AND (broken <= (100)::numeric)))),
    CONSTRAINT cooker_analysis_records_remaining_check CHECK (((remaining IS NULL) OR ((remaining >= (0)::numeric) AND (remaining <= (100)::numeric)))),
    CONSTRAINT cooker_analysis_records_rice_check CHECK (((rice IS NULL) OR ((rice >= (0)::numeric) AND (rice <= (100)::numeric)))),
    CONSTRAINT cooker_analysis_records_stage_check CHECK ((stage = ANY (ARRAY['before'::text, 'during'::text, 'after'::text])))
);


--
-- Name: cooker_holding_entries; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.cooker_holding_entries (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    cooker_id uuid NOT NULL,
    plant_batch_id uuid NOT NULL,
    quantity numeric(12,3) NOT NULL,
    status text DEFAULT 'open'::text NOT NULL,
    entered_at timestamp with time zone DEFAULT now() NOT NULL,
    closed_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT cooker_holding_entries_quantity_check CHECK ((quantity > (0)::numeric)),
    CONSTRAINT cooker_holding_entries_status_check CHECK ((status = ANY (ARRAY['open'::text, 'closed'::text])))
);


--
-- Name: cooker_operation_destinations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.cooker_operation_destinations (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    cooker_operation_id uuid NOT NULL,
    destination_silo_id uuid NOT NULL,
    quantity numeric(12,3) NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT cooker_operation_destinations_quantity_check CHECK ((quantity > (0)::numeric))
);


--
-- Name: cooker_operation_sources; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.cooker_operation_sources (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    cooker_operation_id uuid NOT NULL,
    source_paddy_silo_id uuid NOT NULL,
    paddy_batch_id uuid,
    paddy_issued_for_production_id uuid,
    quantity numeric(12,3) NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    dried_plant_batch_id uuid,
    plant_batch_id uuid,
    CONSTRAINT cooker_operation_sources_one_batch_check CHECK ((((
CASE
    WHEN (paddy_batch_id IS NULL) THEN 0
    ELSE 1
END +
CASE
    WHEN (plant_batch_id IS NULL) THEN 0
    ELSE 1
END) +
CASE
    WHEN (dried_plant_batch_id IS NULL) THEN 0
    ELSE 1
END) = 1)),
    CONSTRAINT cooker_operation_sources_quantity_check CHECK ((quantity > (0)::numeric))
);


--
-- Name: cooker_operations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.cooker_operations (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    cooker_id uuid NOT NULL,
    source_paddy_silo_id uuid NOT NULL,
    paddy_batch_id uuid,
    paddy_issued_for_production_id uuid,
    quantity numeric(12,3) NOT NULL,
    process text NOT NULL,
    status text DEFAULT 'issued'::text NOT NULL,
    issued_at timestamp with time zone DEFAULT now() NOT NULL,
    cooking_started_at timestamp with time zone,
    cooking_completed_at timestamp with time zone,
    unload_started_at timestamp with time zone,
    unload_completed_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    process_done text,
    transfer_completed_at timestamp with time zone,
    dried_plant_batch_id uuid,
    source_variety text,
    source_process text,
    plant_batch_id uuid,
    batch_number integer,
    target_duration_seconds integer,
    actual_duration_seconds integer,
    lifecycle_version text DEFAULT 'clean_v1'::text,
    CONSTRAINT cooker_operations_quantity_check CHECK ((quantity > (0)::numeric)),
    CONSTRAINT cooker_operations_status_check CHECK ((status = ANY (ARRAY['issued'::text, 'cooking'::text, 'completed'::text, 'unloading'::text, 'unloaded'::text])))
);


--
-- Name: cooker_plant_batch_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.cooker_plant_batch_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: cooker_plant_batches; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.cooker_plant_batches (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    cooker_operation_id uuid NOT NULL,
    batch_number integer DEFAULT nextval('public.cooker_plant_batch_seq'::regclass) NOT NULL,
    total_quantity numeric(12,3) NOT NULL,
    remaining_quantity numeric(12,3) NOT NULL,
    process text NOT NULL,
    process_done text NOT NULL,
    variety text NOT NULL,
    status text DEFAULT 'issued'::text NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT cooker_plant_batches_process_done_check CHECK ((process_done = ANY (ARRAY['steam'::text, 'boiled'::text]))),
    CONSTRAINT cooker_plant_batches_remaining_quantity_check CHECK ((remaining_quantity >= (0)::numeric)),
    CONSTRAINT cooker_plant_batches_status_check CHECK ((status = ANY (ARRAY['issued'::text, 'cooking'::text, 'completed'::text, 'unloaded'::text]))),
    CONSTRAINT cooker_plant_batches_total_quantity_check CHECK ((total_quantity > (0)::numeric))
);


--
-- Name: cooker_runs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.cooker_runs (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    cooker_operation_id uuid NOT NULL,
    run_number integer NOT NULL,
    started_at timestamp with time zone DEFAULT now() NOT NULL,
    ended_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    target_duration_seconds integer,
    lineage_key text,
    process_cycle_number integer,
    process_done text,
    CONSTRAINT cooker_runs_target_duration_seconds_check CHECK (((target_duration_seconds IS NULL) OR (target_duration_seconds > 0)))
);


--
-- Name: cooker_unload_batches; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.cooker_unload_batches (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    cooked_plant_batch_id uuid NOT NULL,
    cooker_operation_id uuid NOT NULL,
    cooker_id uuid NOT NULL,
    status text DEFAULT 'transfer_pending'::text NOT NULL,
    unload_quantity numeric(12,3) NOT NULL,
    started_at timestamp with time zone DEFAULT now() NOT NULL,
    completed_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT cooker_unload_batches_status_check CHECK ((status = ANY (ARRAY['transfer_pending'::text, 'completed'::text]))),
    CONSTRAINT cooker_unload_batches_unload_quantity_check CHECK ((unload_quantity > (0)::numeric))
);


--
-- Name: cooker_unload_destinations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.cooker_unload_destinations (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    cooker_unload_batch_id uuid NOT NULL,
    target_silo_id uuid NOT NULL,
    quantity numeric(12,3) NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT cooker_unload_destinations_quantity_check CHECK ((quantity > (0)::numeric))
);


--
-- Name: dried_plant_batch_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.dried_plant_batch_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: dried_plant_batch_sources; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.dried_plant_batch_sources (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    dried_plant_batch_id uuid,
    plant_batch_id uuid,
    source_quantity numeric(12,3) DEFAULT 0 NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    dried_source_batch_id uuid,
    cooked_plant_batch_id uuid,
    dryer_run_id uuid,
    CONSTRAINT dried_plant_batch_sources_source_check CHECK ((((
CASE
    WHEN (plant_batch_id IS NULL) THEN 0
    ELSE 1
END +
CASE
    WHEN (dried_source_batch_id IS NULL) THEN 0
    ELSE 1
END) +
CASE
    WHEN (cooked_plant_batch_id IS NULL) THEN 0
    ELSE 1
END) = 1))
);


--
-- Name: dried_plant_batches; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.dried_plant_batches (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    dryer_id uuid NOT NULL,
    dryer_run_id uuid,
    batch_number integer NOT NULL,
    total_quantity numeric(12,3) DEFAULT 0 NOT NULL,
    status text DEFAULT 'active'::text NOT NULL,
    started_at timestamp with time zone DEFAULT now() NOT NULL,
    completed_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    unloaded_quantity numeric(12,3) DEFAULT 0,
    remaining_quantity numeric(12,3),
    transfer_pending_at timestamp with time zone,
    transfer_completed_at timestamp with time zone,
    source_load_id uuid,
    lifecycle_version text DEFAULT 'clean_v1'::text
);


--
-- Name: dryer_holding_entries; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.dryer_holding_entries (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    dryer_id uuid NOT NULL,
    plant_batch_id uuid NOT NULL,
    quantity numeric(12,3) NOT NULL,
    status text DEFAULT 'open'::text NOT NULL,
    entered_at timestamp with time zone DEFAULT now() NOT NULL,
    closed_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT dryer_holding_entries_quantity_check CHECK ((quantity > (0)::numeric)),
    CONSTRAINT dryer_holding_entries_status_check CHECK ((status = ANY (ARRAY['open'::text, 'closed'::text])))
);


--
-- Name: dryer_runs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.dryer_runs (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    dryer_id uuid NOT NULL,
    started_at timestamp with time zone DEFAULT now() NOT NULL,
    ended_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    plant_batch_id uuid,
    dried_plant_batch_id uuid,
    run_number integer,
    target_duration_seconds integer,
    lineage_key text,
    process_cycle_number integer,
    batch_number integer,
    actual_duration_seconds integer,
    lifecycle_version text DEFAULT 'clean_v1'::text,
    CONSTRAINT dryer_runs_target_duration_seconds_check CHECK (((target_duration_seconds IS NULL) OR (target_duration_seconds > 0)))
);


--
-- Name: dryer_source_allocations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.dryer_source_allocations (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    drying_session_id text NOT NULL,
    source_silo_id uuid NOT NULL,
    source_type text NOT NULL,
    source_batch_id uuid NOT NULL,
    quantity numeric(12,3) NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    plant_batch_id uuid,
    CONSTRAINT dryer_source_allocations_quantity_check CHECK ((quantity > (0)::numeric)),
    CONSTRAINT dryer_source_allocations_source_type_check CHECK ((source_type = ANY (ARRAY['plant_batch'::text, 'dried_plant_batch'::text, 'cooked_plant_batch'::text, 'paddy_batch'::text])))
);


--
-- Name: drying_events; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.drying_events (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    issued_group_key text,
    paddy_issued_for_production_id uuid,
    dryer_id uuid,
    paddy_silo_id uuid,
    qty numeric(12,3) DEFAULT 0 NOT NULL,
    status text DEFAULT 'issued'::text NOT NULL,
    unload_silo_id uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    unloaded_at timestamp with time zone,
    silo_selection_order integer,
    dryer_selection_order integer,
    drying_session_id text,
    plant_batch_id uuid,
    process text,
    variety text,
    dried_plant_batch_id uuid
);


--
-- Name: COLUMN drying_events.qty; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.drying_events.qty IS 'Quantity in TONS';


--
-- Name: dryer_transfer_events; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.dryer_transfer_events AS
 SELECT id,
    issued_group_key,
    paddy_issued_for_production_id,
    dryer_id,
    paddy_silo_id,
    qty,
    status,
    unload_silo_id,
    created_at,
    unloaded_at,
    silo_selection_order,
    dryer_selection_order,
    drying_session_id
   FROM public.drying_events e
  WHERE ((paddy_silo_id IS NOT NULL) AND (dryer_id IS NOT NULL) AND ((status = 'issued'::text) OR (status = 'unloaded'::text)));


--
-- Name: VIEW dryer_transfer_events; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON VIEW public.dryer_transfer_events IS 'Transfer records for the physical Paddy Silo -> Dryer movement. The actual table remains drying_events because the later drying lifecycle also uses it.';


--
-- Name: godown_lot_inventory; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.godown_lot_inventory (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    godown_id uuid NOT NULL,
    lot_number text NOT NULL,
    quantity_qtl numeric(12,3) DEFAULT 0 NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: godown_lots; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.godown_lots (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    lot_number text NOT NULL,
    storage_place_id uuid NOT NULL,
    batch_id uuid,
    quantity numeric DEFAULT 0 NOT NULL,
    source_event_id uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: govt_agencies; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.govt_agencies (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    name text NOT NULL,
    contact text,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: govt_obligations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.govt_obligations (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    agency_id uuid,
    batch_id uuid,
    paddy_received_qtl numeric(12,3) NOT NULL,
    rice_due_qtl numeric(12,3) NOT NULL,
    rice_returned_qtl numeric(12,3) DEFAULT 0 NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: holding_movements; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.holding_movements (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    holding_id uuid NOT NULL,
    movement_type text NOT NULL,
    qty numeric DEFAULT 0 NOT NULL,
    movement_time timestamp with time zone DEFAULT now() NOT NULL,
    source_location_id uuid,
    destination_location_id uuid,
    operator_id uuid,
    operator_name text,
    note text,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: holdings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.holdings (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    batch_number text,
    parent_batch_id uuid,
    variety text,
    quantity_loaded numeric DEFAULT 0 NOT NULL,
    load_time timestamp with time zone DEFAULT now() NOT NULL,
    quantity_unloaded_total numeric DEFAULT 0 NOT NULL,
    remaining_quantity numeric DEFAULT 0 NOT NULL,
    source_location_id uuid,
    current_location_id uuid,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: input_batch_timeline; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.input_batch_timeline (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    paddy_issued_id uuid NOT NULL,
    action text NOT NULL,
    actor_id uuid,
    actor_email text,
    summary text,
    details jsonb,
    created_at timestamp with time zone DEFAULT now()
);


--
-- Name: interest_calculations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.interest_calculations (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    loan_id uuid NOT NULL,
    due_date date NOT NULL,
    principal_amount numeric(14,2) NOT NULL,
    interest_rate numeric(6,2) NOT NULL,
    interest_amount numeric(14,2) NOT NULL,
    status text DEFAULT 'pending'::text NOT NULL,
    paid_at timestamp with time zone,
    notes text,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: inventory; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.inventory (
    product public.product_type NOT NULL,
    quantity_qtl numeric(14,3) DEFAULT 0 NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: mill_analysis_records; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.mill_analysis_records (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    mill_transfer_id uuid NOT NULL,
    stage text NOT NULL,
    broken numeric,
    rice numeric,
    discolour_grain numeric,
    moisture numeric,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    created_by uuid,
    CONSTRAINT mill_analysis_records_broken_check CHECK (((broken IS NULL) OR ((broken >= (0)::numeric) AND (broken <= (100)::numeric)))),
    CONSTRAINT mill_analysis_records_discolour_grain_check CHECK (((discolour_grain IS NULL) OR ((discolour_grain >= (0)::numeric) AND (discolour_grain <= (100)::numeric)))),
    CONSTRAINT mill_analysis_records_moisture_check CHECK (((moisture IS NULL) OR ((moisture >= (0)::numeric) AND (moisture <= (100)::numeric)))),
    CONSTRAINT mill_analysis_records_rice_check CHECK (((rice IS NULL) OR ((rice >= (0)::numeric) AND (rice <= (100)::numeric)))),
    CONSTRAINT mill_analysis_records_stage_check CHECK ((stage = ANY (ARRAY['before'::text, 'during'::text, 'after'::text])))
);


--
-- Name: mill_transfers; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.mill_transfers (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    source_silo_id uuid NOT NULL,
    source_event_id uuid NOT NULL,
    paddy_batch_id uuid NOT NULL,
    paddy_issued_for_production_id uuid NOT NULL,
    batch_number text NOT NULL,
    quantity numeric(12,3) NOT NULL,
    variety text NOT NULL,
    process text NOT NULL,
    status text DEFAULT 'issued'::text NOT NULL,
    issued_at timestamp with time zone DEFAULT now() NOT NULL,
    completed_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT mill_transfers_quantity_check CHECK ((quantity > (0)::numeric)),
    CONSTRAINT mill_transfers_status_check CHECK ((status = ANY (ARRAY['issued'::text, 'completed'::text])))
);


--
-- Name: paddy_intakes; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.paddy_intakes (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    batch_id uuid NOT NULL,
    intake_date date DEFAULT CURRENT_DATE NOT NULL,
    truck_number text,
    gross_weight_qtl numeric(12,3) NOT NULL,
    tare_weight_qtl numeric(12,3) DEFAULT 0 NOT NULL,
    deduction_qtl numeric(12,3) DEFAULT 0 NOT NULL,
    net_quantity_qtl numeric(12,3) NOT NULL,
    moisture_pct numeric(5,2),
    remarks text,
    photo_urls text[] DEFAULT '{}'::text[],
    created_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    number_of_bags integer,
    bag_size text,
    lot_number text,
    truck_owner_name text,
    truck_owner_number text,
    truck_owner_party_id uuid,
    unload_started_at timestamp with time zone,
    unload_completed_at timestamp with time zone,
    purchase_rate_qtl numeric(12,2),
    truck_sheet_number text,
    paddy_silo_id uuid,
    batti_id uuid
);


--
-- Name: COLUMN paddy_intakes.gross_weight_qtl; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.paddy_intakes.gross_weight_qtl IS 'Gross weight in QUINTALS (1 quintal = 100 kg)';


--
-- Name: COLUMN paddy_intakes.tare_weight_qtl; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.paddy_intakes.tare_weight_qtl IS 'Tare weight in QUINTALS (1 quintal = 100 kg)';


--
-- Name: COLUMN paddy_intakes.deduction_qtl; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.paddy_intakes.deduction_qtl IS 'Deduction in QUINTALS (1 quintal = 100 kg)';


--
-- Name: COLUMN paddy_intakes.net_quantity_qtl; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.paddy_intakes.net_quantity_qtl IS 'Net quantity in QUINTALS (1 quintal = 100 kg)';


--
-- Name: COLUMN paddy_intakes.purchase_rate_qtl; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.paddy_intakes.purchase_rate_qtl IS 'Optional default purchase rate in INR per quintal for this intake';


--
-- Name: paddy_issue_batch_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.paddy_issue_batch_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: paddy_issued_for_production; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.paddy_issued_for_production (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    batch_id uuid NOT NULL,
    issued_qty numeric(12,3) NOT NULL,
    used_qty numeric(12,3) DEFAULT 0 NOT NULL,
    issued_date timestamp with time zone NOT NULL,
    created_at timestamp with time zone DEFAULT now(),
    updated_at timestamp with time zone DEFAULT now(),
    issue_name text,
    issued_by uuid,
    issued_by_email text,
    issued_at timestamp with time zone DEFAULT now(),
    process text,
    is_deleted boolean DEFAULT false NOT NULL,
    deleted_at timestamp with time zone,
    deleted_by uuid,
    deleted_by_email text,
    deleted_action text,
    auto_issued boolean DEFAULT false,
    is_reversed boolean DEFAULT false,
    drying_event_id uuid,
    status text
);


--
-- Name: paddy_issued_for_production_delete_actions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.paddy_issued_for_production_delete_actions (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    paddy_issued_for_production_id uuid NOT NULL,
    action text NOT NULL,
    deleted_by uuid,
    deleted_by_email text,
    deleted_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: paddy_production_issues; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.paddy_production_issues (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    batch_id uuid NOT NULL,
    quantity_qtl numeric(12,3) NOT NULL,
    notes text,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: parties; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.parties (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    name text NOT NULL,
    party_category public.party_category DEFAULT 'supplier'::public.party_category NOT NULL,
    phone text,
    truck_number text,
    default_expense_category public.expense_category DEFAULT 'labour'::public.expense_category NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    default_collection_category public.collection_category DEFAULT 'rice_sale'::public.collection_category NOT NULL,
    updated_by uuid
);


--
-- Name: pending_issue_activity_states; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.pending_issue_activity_states (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    drying_session_id text NOT NULL,
    storage_place_id uuid NOT NULL,
    previous_activity_status text,
    previous_drying_status text,
    created_at timestamp with time zone DEFAULT now()
);


--
-- Name: plant_batch_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.plant_batch_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: plant_batch_source_allocations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.plant_batch_source_allocations (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    plant_batch_id uuid NOT NULL,
    source_silo_id uuid,
    source_batch_type text NOT NULL,
    source_batch_id uuid,
    source_issue_id uuid,
    quantity numeric(12,3) NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT plant_batch_source_allocations_quantity_check CHECK ((quantity > (0)::numeric))
);


--
-- Name: plant_batches; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.plant_batches (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    drying_session_id text NOT NULL,
    plant_batch_number integer NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    paddy_batch_id uuid,
    allocation_identity_key text,
    originating_issue_id uuid,
    source_batch_type text,
    source_batch_id uuid,
    issued_quantity numeric(12,3),
    lifecycle_version text DEFAULT 'clean_v1'::text
);


--
-- Name: TABLE plant_batches; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON TABLE public.plant_batches IS 'Parent entity for the overall operational Plant Batch; technical drying_session_id remains as the existing compatibility key.';


--
-- Name: COLUMN plant_batches.drying_session_id; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.plant_batches.drying_session_id IS 'Existing technical session identifier kept for compatibility with current drying workflow and relationships.';


--
-- Name: COLUMN plant_batches.plant_batch_number; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.plant_batches.plant_batch_number IS 'Human-readable sequential Plant Batch number shown in the UI, resets with master reset only.';


--
-- Name: polish_batch_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.polish_batch_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: polishing_batch_destinations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.polishing_batch_destinations (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    polishing_batch_id uuid NOT NULL,
    final_rice_silo_id uuid NOT NULL,
    quantity_qtl numeric(12,3),
    remaining_qty_qtl numeric(12,3),
    sequence_no integer DEFAULT 0 NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: polishing_batch_polishers; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.polishing_batch_polishers (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    polishing_batch_id uuid NOT NULL,
    polisher_id uuid NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: polishing_batches; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.polishing_batches (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    batch_number text NOT NULL,
    rice_batch_id uuid NOT NULL,
    input_qty_qtl numeric(12,3) NOT NULL,
    output_qty_qtl numeric(12,3),
    status text DEFAULT 'in_progress'::text NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    completed_at timestamp with time zone,
    completed_by uuid
);


--
-- Name: polishing_runs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.polishing_runs (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    created_at timestamp with time zone DEFAULT now(),
    production_run_id uuid,
    process_date date NOT NULL,
    input_rice_qty numeric(12,3) NOT NULL,
    output_polished_rice_qty numeric(12,3),
    polishing_recovery_pct numeric(5,2),
    rice_silo_id uuid,
    notes text,
    user_id uuid DEFAULT auth.uid() NOT NULL,
    rice_batch_id uuid,
    polishing_batch_id uuid,
    process text,
    CONSTRAINT polishing_runs_input_rice_qty_check CHECK ((input_rice_qty > (0)::numeric)),
    CONSTRAINT polishing_runs_output_polished_rice_qty_check CHECK (((output_polished_rice_qty IS NULL) OR (output_polished_rice_qty > (0)::numeric)))
);


--
-- Name: process_cycle_history; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.process_cycle_history (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    lineage_key text NOT NULL,
    cycle_number integer NOT NULL,
    process_type text NOT NULL,
    process_name text NOT NULL,
    dryer_run_id uuid,
    cooker_run_id uuid,
    started_at timestamp with time zone NOT NULL,
    ended_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    physical_place_id uuid,
    CONSTRAINT process_cycle_history_check CHECK (((dryer_run_id IS NOT NULL) <> (cooker_run_id IS NOT NULL))),
    CONSTRAINT process_cycle_history_process_type_check CHECK ((process_type = ANY (ARRAY['dryer'::text, 'cooker'::text])))
);


--
-- Name: production_runs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.production_runs (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    run_date date DEFAULT CURRENT_DATE NOT NULL,
    batch_id uuid NOT NULL,
    paddy_used_qtl numeric(12,3) NOT NULL,
    rice_qtl numeric(12,3) DEFAULT 0 NOT NULL,
    bran_qtl numeric(12,3) DEFAULT 0 NOT NULL,
    broken_rice_qtl numeric(12,3) DEFAULT 0 NOT NULL,
    husk_qtl numeric(12,3) DEFAULT 0 NOT NULL,
    recovery_pct numeric(6,2) GENERATED ALWAYS AS (
CASE
    WHEN (paddy_used_qtl > (0)::numeric) THEN round(((rice_qtl / paddy_used_qtl) * (100)::numeric), 2)
    ELSE (0)::numeric
END) STORED,
    notes text,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    paddy_issued_for_production_id uuid,
    batti_id uuid,
    rice_silo_id uuid,
    paddy_silo_id uuid,
    process text
);


--
-- Name: COLUMN production_runs.paddy_used_qtl; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.production_runs.paddy_used_qtl IS 'Paddy used in TONS';


--
-- Name: COLUMN production_runs.rice_qtl; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.production_runs.rice_qtl IS 'Output rice in TONS';


--
-- Name: COLUMN production_runs.bran_qtl; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.production_runs.bran_qtl IS 'Output bran in TONS';


--
-- Name: COLUMN production_runs.broken_rice_qtl; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.production_runs.broken_rice_qtl IS 'Output broken rice in TONS';


--
-- Name: COLUMN production_runs.husk_qtl; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.production_runs.husk_qtl IS 'Output husk in TONS';


--
-- Name: profiles; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.profiles (
    id uuid NOT NULL,
    username text,
    full_name text,
    email text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    role_name text,
    CONSTRAINT profiles_role_name_length_check CHECK (((role_name IS NULL) OR ((char_length(btrim(role_name)) >= 1) AND (char_length(btrim(role_name)) <= 80))))
);


--
-- Name: push_alarm_deliveries; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.push_alarm_deliveries (
    run_key text NOT NULL,
    delivered_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: push_subscriptions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.push_subscriptions (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    user_id uuid NOT NULL,
    endpoint text NOT NULL,
    p256dh text NOT NULL,
    auth text NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: rice_batches; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.rice_batches (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    batch_number text NOT NULL,
    quantity_qtl numeric(12,3) NOT NULL,
    remaining_qtl numeric(12,3) NOT NULL,
    grade text,
    variety text,
    status public.batch_status DEFAULT 'available'::public.batch_status NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    source_production_run_id uuid,
    source_mill_batch_id uuid,
    source_rice_batch_id uuid,
    current_silo_id uuid,
    polish_count integer DEFAULT 0 NOT NULL,
    polish_status text DEFAULT 'Unpolished'::text NOT NULL,
    polish_history jsonb DEFAULT '[]'::jsonb NOT NULL,
    movement_history jsonb DEFAULT '[]'::jsonb NOT NULL,
    mill_issued_id uuid,
    rice_silo_id uuid,
    lot_number text,
    process text
);


--
-- Name: rice_sales; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.rice_sales (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    created_at timestamp with time zone DEFAULT now(),
    production_run_id uuid NOT NULL,
    party_id uuid,
    quantity numeric(12,3) NOT NULL,
    sale_date date NOT NULL,
    notes text,
    user_id uuid DEFAULT auth.uid() NOT NULL,
    CONSTRAINT rice_sales_quantity_check CHECK ((quantity > (0)::numeric))
);


--
-- Name: storage_activity_events; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.storage_activity_events (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    physical_place_id uuid NOT NULL,
    event_type text NOT NULL,
    workflow_type text NOT NULL,
    workflow_id uuid,
    quantity numeric(12,3),
    unit text,
    source_place_id uuid,
    destination_place_id uuid,
    event_at timestamp with time zone NOT NULL,
    metadata jsonb DEFAULT '{}'::jsonb NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    created_by uuid,
    plant_batch_id uuid,
    processing_load_id uuid,
    output_batch_id uuid,
    CONSTRAINT storage_activity_events_event_type_check CHECK ((event_type = ANY (ARRAY['loading_started'::text, 'loaded'::text, 'unloading_started'::text, 'unloaded'::text, 'issued_to_production'::text, 'drying_started'::text, 'drying_completed'::text, 'cooking_started'::text, 'cooking_completed'::text, 'operation_cancelled'::text]))),
    CONSTRAINT storage_activity_events_metadata_object_check CHECK ((jsonb_typeof(metadata) = 'object'::text)),
    CONSTRAINT storage_activity_events_quantity_check CHECK (((quantity IS NULL) OR (quantity >= (0)::numeric))),
    CONSTRAINT storage_activity_events_quantity_unit_check CHECK (((quantity IS NULL) OR (unit IS NOT NULL))),
    CONSTRAINT storage_activity_events_unit_check CHECK (((unit IS NULL) OR (unit = ANY (ARRAY['qtl'::text, 'ton'::text])))),
    CONSTRAINT storage_activity_events_workflow_type_check CHECK ((workflow_type = ANY (ARRAY['paddy_intake'::text, 'issue_to_production'::text, 'issue_to_dryer'::text, 'drying'::text, 'dryer_unload'::text, 'cooker_load'::text, 'cooking'::text, 'cooker_unload'::text, 'issue_to_mill'::text, 'rice_silo_transfer'::text, 'final_rice_transfer'::text])))
);


--
-- Name: storage_location_locks; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.storage_location_locks (
    storage_place_id uuid NOT NULL,
    workflow_type text NOT NULL,
    workflow_id text NOT NULL,
    state text NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: storage_places; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.storage_places (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    type text NOT NULL,
    name text NOT NULL,
    created_at timestamp with time zone DEFAULT now(),
    quantity numeric(12,3),
    capacity numeric(12,3),
    activity_status text,
    loading_started_at timestamp with time zone,
    loaded_at timestamp with time zone,
    loading_issue_id uuid,
    loading_qty_qtl numeric,
    loading_batti_id uuid,
    loading_process text,
    loading_variety text,
    loading_started_by uuid,
    loading_completed_by uuid,
    drying_completed_at timestamp with time zone,
    drying_status text,
    drying_started_at timestamp with time zone,
    drying_qty numeric,
    drying_session_id text,
    drying_started_by uuid,
    drying_completed_by uuid,
    dryer_operating_status text DEFAULT 'off'::text,
    unloading_qty numeric,
    remarks text,
    loading_ended_at timestamp with time zone,
    unloading_started_at timestamp with time zone,
    unloading_ended_at timestamp with time zone,
    CONSTRAINT storage_places_dryer_operating_status_check CHECK ((dryer_operating_status = ANY (ARRAY['off'::text, 'running'::text, NULL::text]))),
    CONSTRAINT storage_places_drying_status_check CHECK ((drying_status = ANY (ARRAY['unloading'::text, 'loading'::text, 'holding'::text, NULL::text])))
);


--
-- Name: transaction_audit_log; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.transaction_audit_log (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    record_type text NOT NULL,
    record_id uuid NOT NULL,
    action text NOT NULL,
    entity text NOT NULL,
    summary text NOT NULL,
    old_values jsonb,
    new_values jsonb,
    actor_id uuid,
    actor_email text,
    actor_roles text[],
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: user_roles; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.user_roles (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    user_id uuid NOT NULL,
    role public.app_role NOT NULL
);


--
-- Name: user_tab_permissions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.user_tab_permissions (
    user_id uuid NOT NULL,
    tab_path text NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT user_tab_permissions_tab_path_check CHECK ((tab_path = ANY (ARRAY['/dashboard'::text, '/transactions'::text, '/inventory'::text, '/intake'::text, '/batches'::text, '/production'::text, '/plant'::text, '/mill'::text, '/production-output'::text, '/sales'::text, '/input-batches'::text, '/silos'::text, '/pending-amounts'::text, '/accountant-batches'::text, '/expenses'::text, '/collections'::text, '/cashbook'::text, '/bankbook'::text, '/loans'::text, '/suppliers'::text, '/customers'::text, '/parties'::text, '/govt-obligations'::text, '/reports'::text, '/users'::text, '/attendance'::text, '/storage'::text, '@action:issue_to_production_manager'::text])))
);


--
-- Name: active_unload_batches active_unload_batches_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.active_unload_batches
    ADD CONSTRAINT active_unload_batches_pkey PRIMARY KEY (id);


--
-- Name: active_unload_destinations active_unload_destinations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.active_unload_destinations
    ADD CONSTRAINT active_unload_destinations_pkey PRIMARY KEY (id);


--
-- Name: analysis_records analysis_records_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.analysis_records
    ADD CONSTRAINT analysis_records_pkey PRIMARY KEY (id);


--
-- Name: batch_audit_log batch_audit_log_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.batch_audit_log
    ADD CONSTRAINT batch_audit_log_pkey PRIMARY KEY (id);


--
-- Name: collections collections_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.collections
    ADD CONSTRAINT collections_pkey PRIMARY KEY (id);


--
-- Name: cooked_plant_batch_sources cooked_plant_batch_sources_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cooked_plant_batch_sources
    ADD CONSTRAINT cooked_plant_batch_sources_pkey PRIMARY KEY (id);


--
-- Name: cooked_plant_batches cooked_plant_batches_batch_number_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cooked_plant_batches
    ADD CONSTRAINT cooked_plant_batches_batch_number_key UNIQUE (batch_number);


--
-- Name: cooked_plant_batches cooked_plant_batches_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cooked_plant_batches
    ADD CONSTRAINT cooked_plant_batches_pkey PRIMARY KEY (id);


--
-- Name: cooker_analysis_records cooker_analysis_records_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cooker_analysis_records
    ADD CONSTRAINT cooker_analysis_records_pkey PRIMARY KEY (id);


--
-- Name: cooker_holding_entries cooker_holding_entries_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cooker_holding_entries
    ADD CONSTRAINT cooker_holding_entries_pkey PRIMARY KEY (id);


--
-- Name: cooker_operation_destinations cooker_operation_destinations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cooker_operation_destinations
    ADD CONSTRAINT cooker_operation_destinations_pkey PRIMARY KEY (id);


--
-- Name: cooker_operation_sources cooker_operation_sources_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cooker_operation_sources
    ADD CONSTRAINT cooker_operation_sources_pkey PRIMARY KEY (id);


--
-- Name: cooker_operations cooker_operations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cooker_operations
    ADD CONSTRAINT cooker_operations_pkey PRIMARY KEY (id);


--
-- Name: cooker_plant_batches cooker_plant_batches_cooker_operation_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cooker_plant_batches
    ADD CONSTRAINT cooker_plant_batches_cooker_operation_id_key UNIQUE (cooker_operation_id);


--
-- Name: cooker_plant_batches cooker_plant_batches_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cooker_plant_batches
    ADD CONSTRAINT cooker_plant_batches_pkey PRIMARY KEY (id);


--
-- Name: cooker_runs cooker_runs_cooker_operation_id_run_number_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cooker_runs
    ADD CONSTRAINT cooker_runs_cooker_operation_id_run_number_key UNIQUE (cooker_operation_id, run_number);


--
-- Name: cooker_runs cooker_runs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cooker_runs
    ADD CONSTRAINT cooker_runs_pkey PRIMARY KEY (id);


--
-- Name: cooker_unload_batches cooker_unload_batches_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cooker_unload_batches
    ADD CONSTRAINT cooker_unload_batches_pkey PRIMARY KEY (id);


--
-- Name: cooker_unload_destinations cooker_unload_destinations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cooker_unload_destinations
    ADD CONSTRAINT cooker_unload_destinations_pkey PRIMARY KEY (id);


--
-- Name: customers customers_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.customers
    ADD CONSTRAINT customers_pkey PRIMARY KEY (id);


--
-- Name: dried_plant_batch_sources dried_plant_batch_sources_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dried_plant_batch_sources
    ADD CONSTRAINT dried_plant_batch_sources_pkey PRIMARY KEY (id);


--
-- Name: dried_plant_batches dried_plant_batches_batch_number_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dried_plant_batches
    ADD CONSTRAINT dried_plant_batches_batch_number_key UNIQUE (batch_number);


--
-- Name: dried_plant_batches dried_plant_batches_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dried_plant_batches
    ADD CONSTRAINT dried_plant_batches_pkey PRIMARY KEY (id);


--
-- Name: dryer_holding_entries dryer_holding_entries_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dryer_holding_entries
    ADD CONSTRAINT dryer_holding_entries_pkey PRIMARY KEY (id);


--
-- Name: dryer_runs dryer_runs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dryer_runs
    ADD CONSTRAINT dryer_runs_pkey PRIMARY KEY (id);


--
-- Name: dryer_source_allocations dryer_source_allocations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dryer_source_allocations
    ADD CONSTRAINT dryer_source_allocations_pkey PRIMARY KEY (id);


--
-- Name: drying_events drying_events_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.drying_events
    ADD CONSTRAINT drying_events_pkey PRIMARY KEY (id);


--
-- Name: expenses expenses_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.expenses
    ADD CONSTRAINT expenses_pkey PRIMARY KEY (id);


--
-- Name: godown_lot_inventory godown_lot_inventory_godown_id_lot_number_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.godown_lot_inventory
    ADD CONSTRAINT godown_lot_inventory_godown_id_lot_number_key UNIQUE (godown_id, lot_number);


--
-- Name: godown_lot_inventory godown_lot_inventory_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.godown_lot_inventory
    ADD CONSTRAINT godown_lot_inventory_pkey PRIMARY KEY (id);


--
-- Name: godown_lots godown_lots_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.godown_lots
    ADD CONSTRAINT godown_lots_pkey PRIMARY KEY (id);


--
-- Name: govt_agencies govt_agencies_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.govt_agencies
    ADD CONSTRAINT govt_agencies_pkey PRIMARY KEY (id);


--
-- Name: govt_obligations govt_obligations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.govt_obligations
    ADD CONSTRAINT govt_obligations_pkey PRIMARY KEY (id);


--
-- Name: holding_movements holding_movements_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.holding_movements
    ADD CONSTRAINT holding_movements_pkey PRIMARY KEY (id);


--
-- Name: holdings holdings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.holdings
    ADD CONSTRAINT holdings_pkey PRIMARY KEY (id);


--
-- Name: input_batch_timeline input_batch_timeline_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.input_batch_timeline
    ADD CONSTRAINT input_batch_timeline_pkey PRIMARY KEY (id);


--
-- Name: interest_calculations interest_calculations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.interest_calculations
    ADD CONSTRAINT interest_calculations_pkey PRIMARY KEY (id);


--
-- Name: inventory inventory_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inventory
    ADD CONSTRAINT inventory_pkey PRIMARY KEY (product);


--
-- Name: loans loans_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.loans
    ADD CONSTRAINT loans_pkey PRIMARY KEY (id);


--
-- Name: mill_analysis_records mill_analysis_records_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mill_analysis_records
    ADD CONSTRAINT mill_analysis_records_pkey PRIMARY KEY (id);


--
-- Name: mill_settings mill_settings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mill_settings
    ADD CONSTRAINT mill_settings_pkey PRIMARY KEY (id);


--
-- Name: mill_transfers mill_transfers_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mill_transfers
    ADD CONSTRAINT mill_transfers_pkey PRIMARY KEY (id);


--
-- Name: paddy_batches paddy_batches_batch_number_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.paddy_batches
    ADD CONSTRAINT paddy_batches_batch_number_key UNIQUE (batch_number);


--
-- Name: paddy_batches paddy_batches_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.paddy_batches
    ADD CONSTRAINT paddy_batches_pkey PRIMARY KEY (id);


--
-- Name: paddy_intakes paddy_intakes_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.paddy_intakes
    ADD CONSTRAINT paddy_intakes_pkey PRIMARY KEY (id);


--
-- Name: paddy_issued_for_production_delete_actions paddy_issued_for_production_delete_actions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.paddy_issued_for_production_delete_actions
    ADD CONSTRAINT paddy_issued_for_production_delete_actions_pkey PRIMARY KEY (id);


--
-- Name: paddy_issued_for_production paddy_issued_for_production_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.paddy_issued_for_production
    ADD CONSTRAINT paddy_issued_for_production_pkey PRIMARY KEY (id);


--
-- Name: paddy_production_issues paddy_production_issues_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.paddy_production_issues
    ADD CONSTRAINT paddy_production_issues_pkey PRIMARY KEY (id);


--
-- Name: parties parties_name_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.parties
    ADD CONSTRAINT parties_name_key UNIQUE (name);


--
-- Name: parties parties_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.parties
    ADD CONSTRAINT parties_pkey PRIMARY KEY (id);


--
-- Name: pending_issue_activity_states pending_issue_activity_states_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.pending_issue_activity_states
    ADD CONSTRAINT pending_issue_activity_states_pkey PRIMARY KEY (id);


--
-- Name: plant_batch_source_allocations plant_batch_source_allocations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.plant_batch_source_allocations
    ADD CONSTRAINT plant_batch_source_allocations_pkey PRIMARY KEY (id);


--
-- Name: plant_batches plant_batches_drying_session_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.plant_batches
    ADD CONSTRAINT plant_batches_drying_session_id_key UNIQUE (drying_session_id);


--
-- Name: plant_batches plant_batches_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.plant_batches
    ADD CONSTRAINT plant_batches_pkey PRIMARY KEY (id);


--
-- Name: plant_batches plant_batches_plant_batch_number_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.plant_batches
    ADD CONSTRAINT plant_batches_plant_batch_number_key UNIQUE (plant_batch_number);


--
-- Name: polishing_batch_destinations polishing_batch_destinations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.polishing_batch_destinations
    ADD CONSTRAINT polishing_batch_destinations_pkey PRIMARY KEY (id);


--
-- Name: polishing_batch_polishers polishing_batch_polishers_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.polishing_batch_polishers
    ADD CONSTRAINT polishing_batch_polishers_pkey PRIMARY KEY (id);


--
-- Name: polishing_batch_polishers polishing_batch_polishers_polishing_batch_id_polisher_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.polishing_batch_polishers
    ADD CONSTRAINT polishing_batch_polishers_polishing_batch_id_polisher_id_key UNIQUE (polishing_batch_id, polisher_id);


--
-- Name: polishing_batches polishing_batches_batch_number_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.polishing_batches
    ADD CONSTRAINT polishing_batches_batch_number_key UNIQUE (batch_number);


--
-- Name: polishing_batches polishing_batches_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.polishing_batches
    ADD CONSTRAINT polishing_batches_pkey PRIMARY KEY (id);


--
-- Name: polishing_runs polishing_runs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.polishing_runs
    ADD CONSTRAINT polishing_runs_pkey PRIMARY KEY (id);


--
-- Name: process_cycle_history process_cycle_history_cooker_run_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.process_cycle_history
    ADD CONSTRAINT process_cycle_history_cooker_run_id_key UNIQUE (cooker_run_id);


--
-- Name: process_cycle_history process_cycle_history_dryer_run_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.process_cycle_history
    ADD CONSTRAINT process_cycle_history_dryer_run_id_key UNIQUE (dryer_run_id);


--
-- Name: process_cycle_history process_cycle_history_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.process_cycle_history
    ADD CONSTRAINT process_cycle_history_pkey PRIMARY KEY (id);


--
-- Name: procurements procurements_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.procurements
    ADD CONSTRAINT procurements_pkey PRIMARY KEY (id);


--
-- Name: production_runs production_runs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.production_runs
    ADD CONSTRAINT production_runs_pkey PRIMARY KEY (id);


--
-- Name: profiles profiles_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.profiles
    ADD CONSTRAINT profiles_pkey PRIMARY KEY (id);


--
-- Name: profiles profiles_username_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.profiles
    ADD CONSTRAINT profiles_username_key UNIQUE (username);


--
-- Name: push_alarm_deliveries push_alarm_deliveries_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.push_alarm_deliveries
    ADD CONSTRAINT push_alarm_deliveries_pkey PRIMARY KEY (run_key);


--
-- Name: push_subscriptions push_subscriptions_endpoint_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.push_subscriptions
    ADD CONSTRAINT push_subscriptions_endpoint_key UNIQUE (endpoint);


--
-- Name: push_subscriptions push_subscriptions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.push_subscriptions
    ADD CONSTRAINT push_subscriptions_pkey PRIMARY KEY (id);


--
-- Name: rice_batches rice_batches_batch_number_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rice_batches
    ADD CONSTRAINT rice_batches_batch_number_key UNIQUE (batch_number);


--
-- Name: rice_batches rice_batches_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rice_batches
    ADD CONSTRAINT rice_batches_pkey PRIMARY KEY (id);


--
-- Name: rice_sales rice_sales_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rice_sales
    ADD CONSTRAINT rice_sales_pkey PRIMARY KEY (id);


--
-- Name: sales sales_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sales
    ADD CONSTRAINT sales_pkey PRIMARY KEY (id);


--
-- Name: storage_activity_events storage_activity_events_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.storage_activity_events
    ADD CONSTRAINT storage_activity_events_pkey PRIMARY KEY (id);


--
-- Name: storage_location_locks storage_location_locks_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.storage_location_locks
    ADD CONSTRAINT storage_location_locks_pkey PRIMARY KEY (storage_place_id);


--
-- Name: storage_places storage_places_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.storage_places
    ADD CONSTRAINT storage_places_pkey PRIMARY KEY (id);


--
-- Name: supplier_payments supplier_payments_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.supplier_payments
    ADD CONSTRAINT supplier_payments_pkey PRIMARY KEY (id);


--
-- Name: suppliers suppliers_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.suppliers
    ADD CONSTRAINT suppliers_pkey PRIMARY KEY (id);


--
-- Name: transaction_audit_log transaction_audit_log_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.transaction_audit_log
    ADD CONSTRAINT transaction_audit_log_pkey PRIMARY KEY (id);


--
-- Name: pending_issue_activity_states uq_pending_issue_per_storage_session; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.pending_issue_activity_states
    ADD CONSTRAINT uq_pending_issue_per_storage_session UNIQUE (drying_session_id, storage_place_id);


--
-- Name: user_roles user_roles_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_roles
    ADD CONSTRAINT user_roles_pkey PRIMARY KEY (id);


--
-- Name: user_roles user_roles_user_id_role_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_roles
    ADD CONSTRAINT user_roles_user_id_role_key UNIQUE (user_id, role);


--
-- Name: user_tab_permissions user_tab_permissions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_tab_permissions
    ADD CONSTRAINT user_tab_permissions_pkey PRIMARY KEY (user_id, tab_path);


--
-- Name: batch_audit_log_batch_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX batch_audit_log_batch_idx ON public.batch_audit_log USING btree (batch_id, created_at DESC);


--
-- Name: coll_batch_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX coll_batch_idx ON public.collections USING btree (batch_id);


--
-- Name: godown_lots_unique_lot_per_place; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX godown_lots_unique_lot_per_place ON public.godown_lots USING btree (lot_number, storage_place_id);


--
-- Name: idx_active_unload_batches_dried_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_active_unload_batches_dried_id ON public.active_unload_batches USING btree (dried_plant_batch_id);


--
-- Name: idx_active_unload_batches_dryer_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_active_unload_batches_dryer_id ON public.active_unload_batches USING btree (dryer_id);


--
-- Name: idx_active_unload_batches_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_active_unload_batches_status ON public.active_unload_batches USING btree (status);


--
-- Name: idx_active_unload_destinations_batch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_active_unload_destinations_batch_id ON public.active_unload_destinations USING btree (active_unload_batch_id);


--
-- Name: idx_active_unload_destinations_silo_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_active_unload_destinations_silo_id ON public.active_unload_destinations USING btree (target_silo_id);


--
-- Name: idx_analysis_records_created_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_analysis_records_created_at ON public.analysis_records USING btree (created_at DESC);


--
-- Name: idx_analysis_records_dried_plant_batch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_analysis_records_dried_plant_batch_id ON public.analysis_records USING btree (dried_plant_batch_id);


--
-- Name: idx_analysis_records_group_key; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_analysis_records_group_key ON public.analysis_records USING btree (analysis_group_key, created_at DESC);


--
-- Name: idx_analysis_records_plant_batch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_analysis_records_plant_batch_id ON public.analysis_records USING btree (plant_batch_id);


--
-- Name: idx_analysis_records_session_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_analysis_records_session_id ON public.analysis_records USING btree (drying_session_id);


--
-- Name: idx_analysis_records_stage; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_analysis_records_stage ON public.analysis_records USING btree (stage);


--
-- Name: idx_collections_category; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_collections_category ON public.collections USING btree (collection_category);


--
-- Name: idx_collections_party_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_collections_party_id ON public.collections USING btree (party_id);


--
-- Name: idx_cooked_batches_dried_batch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_cooked_batches_dried_batch_id ON public.cooked_plant_batches USING btree (dried_plant_batch_id);


--
-- Name: idx_cooked_batches_operation; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_cooked_batches_operation ON public.cooked_plant_batches USING btree (cooker_operation_id);


--
-- Name: idx_cooked_batches_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_cooked_batches_status ON public.cooked_plant_batches USING btree (status);


--
-- Name: idx_cooked_plant_batch_sources_batch; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_cooked_plant_batch_sources_batch ON public.cooked_plant_batch_sources USING btree (cooked_plant_batch_id);


--
-- Name: idx_cooker_analysis_batch; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_cooker_analysis_batch ON public.cooker_analysis_records USING btree (cooked_plant_batch_id, created_at DESC);


--
-- Name: idx_cooker_analysis_operation; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_cooker_analysis_operation ON public.cooker_analysis_records USING btree (cooker_operation_id, created_at DESC);


--
-- Name: idx_cooker_analysis_plant_batch; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_cooker_analysis_plant_batch ON public.cooker_analysis_records USING btree (cooker_plant_batch_id, created_at DESC);


--
-- Name: idx_cooker_analysis_scope; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_cooker_analysis_scope ON public.cooker_analysis_records USING btree (analysis_scope, created_at DESC);


--
-- Name: idx_cooker_holding_entries_open; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_cooker_holding_entries_open ON public.cooker_holding_entries USING btree (cooker_id, entered_at) WHERE (status = 'open'::text);


--
-- Name: idx_cooker_operation_destinations_operation_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_cooker_operation_destinations_operation_id ON public.cooker_operation_destinations USING btree (cooker_operation_id);


--
-- Name: idx_cooker_operation_destinations_silo_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_cooker_operation_destinations_silo_id ON public.cooker_operation_destinations USING btree (destination_silo_id);


--
-- Name: idx_cooker_operation_sources_dried_batch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_cooker_operation_sources_dried_batch_id ON public.cooker_operation_sources USING btree (dried_plant_batch_id);


--
-- Name: idx_cooker_operation_sources_operation_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_cooker_operation_sources_operation_id ON public.cooker_operation_sources USING btree (cooker_operation_id);


--
-- Name: idx_cooker_operation_sources_paddy_batch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_cooker_operation_sources_paddy_batch_id ON public.cooker_operation_sources USING btree (paddy_batch_id);


--
-- Name: idx_cooker_operation_sources_plant_batch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_cooker_operation_sources_plant_batch_id ON public.cooker_operation_sources USING btree (plant_batch_id);


--
-- Name: idx_cooker_operation_sources_source_silo_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_cooker_operation_sources_source_silo_id ON public.cooker_operation_sources USING btree (source_paddy_silo_id);


--
-- Name: idx_cooker_operations_cooker_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_cooker_operations_cooker_id ON public.cooker_operations USING btree (cooker_id);


--
-- Name: idx_cooker_operations_dried_batch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_cooker_operations_dried_batch_id ON public.cooker_operations USING btree (dried_plant_batch_id);


--
-- Name: idx_cooker_operations_paddy_batch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_cooker_operations_paddy_batch_id ON public.cooker_operations USING btree (paddy_batch_id);


--
-- Name: idx_cooker_operations_source_silo_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_cooker_operations_source_silo_id ON public.cooker_operations USING btree (source_paddy_silo_id);


--
-- Name: idx_cooker_operations_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_cooker_operations_status ON public.cooker_operations USING btree (status);


--
-- Name: idx_cooker_plant_batches_operation; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_cooker_plant_batches_operation ON public.cooker_plant_batches USING btree (cooker_operation_id);


--
-- Name: idx_cooker_plant_batches_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_cooker_plant_batches_status ON public.cooker_plant_batches USING btree (status);


--
-- Name: idx_cooker_runs_operation; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_cooker_runs_operation ON public.cooker_runs USING btree (cooker_operation_id, started_at);


--
-- Name: idx_cooker_unload_batch_operation; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_cooker_unload_batch_operation ON public.cooker_unload_batches USING btree (cooker_operation_id);


--
-- Name: idx_cooker_unload_destinations_batch; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_cooker_unload_destinations_batch ON public.cooker_unload_destinations USING btree (cooker_unload_batch_id);


--
-- Name: idx_customers_party_category; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_customers_party_category ON public.customers USING btree (party_category);


--
-- Name: idx_dried_batch_sources_cooked_source; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_dried_batch_sources_cooked_source ON public.dried_plant_batch_sources USING btree (cooked_plant_batch_id);


--
-- Name: idx_dried_batch_sources_dried_source; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_dried_batch_sources_dried_source ON public.dried_plant_batch_sources USING btree (dried_source_batch_id);


--
-- Name: idx_dried_batch_sources_dryer_run; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_dried_batch_sources_dryer_run ON public.dried_plant_batch_sources USING btree (dryer_run_id);


--
-- Name: idx_dried_plant_batch_sources_composite; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_dried_plant_batch_sources_composite ON public.dried_plant_batch_sources USING btree (dried_plant_batch_id, plant_batch_id);


--
-- Name: idx_dried_plant_batch_sources_dried_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_dried_plant_batch_sources_dried_id ON public.dried_plant_batch_sources USING btree (dried_plant_batch_id);


--
-- Name: idx_dried_plant_batch_sources_plant_batch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_dried_plant_batch_sources_plant_batch_id ON public.dried_plant_batch_sources USING btree (plant_batch_id);


--
-- Name: idx_dried_plant_batches_batch_number; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_dried_plant_batches_batch_number ON public.dried_plant_batches USING btree (batch_number);


--
-- Name: idx_dried_plant_batches_dryer_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_dried_plant_batches_dryer_id ON public.dried_plant_batches USING btree (dryer_id);


--
-- Name: idx_dried_plant_batches_dryer_run_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_dried_plant_batches_dryer_run_id ON public.dried_plant_batches USING btree (dryer_run_id);


--
-- Name: idx_dried_plant_batches_started_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_dried_plant_batches_started_at ON public.dried_plant_batches USING btree (started_at DESC);


--
-- Name: idx_dried_plant_batches_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_dried_plant_batches_status ON public.dried_plant_batches USING btree (status);


--
-- Name: idx_dried_plant_batches_transfer_pending_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_dried_plant_batches_transfer_pending_at ON public.dried_plant_batches USING btree (transfer_pending_at);


--
-- Name: idx_dryer_holding_entries_open; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_dryer_holding_entries_open ON public.dryer_holding_entries USING btree (dryer_id, entered_at) WHERE (status = 'open'::text);


--
-- Name: idx_dryer_runs_dried_plant_batch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_dryer_runs_dried_plant_batch_id ON public.dryer_runs USING btree (dried_plant_batch_id);


--
-- Name: idx_dryer_runs_dryer_batch_run_number; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_dryer_runs_dryer_batch_run_number ON public.dryer_runs USING btree (dryer_id, plant_batch_id, run_number);


--
-- Name: idx_dryer_runs_dryer_batch_started; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_dryer_runs_dryer_batch_started ON public.dryer_runs USING btree (dryer_id, plant_batch_id, started_at);


--
-- Name: idx_dryer_runs_dryer_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_dryer_runs_dryer_id ON public.dryer_runs USING btree (dryer_id);


--
-- Name: idx_dryer_runs_ended_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_dryer_runs_ended_at ON public.dryer_runs USING btree (ended_at);


--
-- Name: idx_dryer_runs_plant_batch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_dryer_runs_plant_batch_id ON public.dryer_runs USING btree (plant_batch_id);


--
-- Name: idx_dryer_runs_run_number; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_dryer_runs_run_number ON public.dryer_runs USING btree (run_number);


--
-- Name: idx_dryer_runs_started_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_dryer_runs_started_at ON public.dryer_runs USING btree (started_at);


--
-- Name: idx_dryer_source_allocations_plant_batch; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_dryer_source_allocations_plant_batch ON public.dryer_source_allocations USING btree (plant_batch_id);


--
-- Name: idx_dryer_source_allocations_session; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_dryer_source_allocations_session ON public.dryer_source_allocations USING btree (drying_session_id, source_silo_id);


--
-- Name: idx_drying_events_dried_plant_batch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_drying_events_dried_plant_batch_id ON public.drying_events USING btree (dried_plant_batch_id);


--
-- Name: idx_drying_events_drying_session_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_drying_events_drying_session_id ON public.drying_events USING btree (drying_session_id);


--
-- Name: idx_drying_events_plant_batch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_drying_events_plant_batch_id ON public.drying_events USING btree (plant_batch_id);


--
-- Name: idx_drying_events_process; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_drying_events_process ON public.drying_events USING btree (process);


--
-- Name: idx_drying_events_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_drying_events_status ON public.drying_events USING btree (status);


--
-- Name: idx_drying_events_variety; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_drying_events_variety ON public.drying_events USING btree (variety);


--
-- Name: idx_expenses_batch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_expenses_batch_id ON public.expenses USING btree (batch_id);


--
-- Name: idx_expenses_party_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_expenses_party_id ON public.expenses USING btree (party_id);


--
-- Name: idx_godown_lot_inventory_godown_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_godown_lot_inventory_godown_id ON public.godown_lot_inventory USING btree (godown_id);


--
-- Name: idx_godown_lot_inventory_lot_number; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_godown_lot_inventory_lot_number ON public.godown_lot_inventory USING btree (lot_number);


--
-- Name: idx_holdings_batch_number; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_holdings_batch_number ON public.holdings USING btree (batch_number);


--
-- Name: idx_holdings_current_location_load_time; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_holdings_current_location_load_time ON public.holdings USING btree (current_location_id, load_time);


--
-- Name: idx_input_batch_timeline_created_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_input_batch_timeline_created_at ON public.input_batch_timeline USING btree (created_at DESC);


--
-- Name: idx_input_batch_timeline_issued_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_input_batch_timeline_issued_id ON public.input_batch_timeline USING btree (paddy_issued_id, created_at DESC);


--
-- Name: idx_mill_analysis_transfer; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_mill_analysis_transfer ON public.mill_analysis_records USING btree (mill_transfer_id, created_at DESC);


--
-- Name: idx_mill_transfers_source_silo; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_mill_transfers_source_silo ON public.mill_transfers USING btree (source_silo_id);


--
-- Name: idx_mill_transfers_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_mill_transfers_status ON public.mill_transfers USING btree (status);


--
-- Name: idx_movements_holding_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_movements_holding_id ON public.holding_movements USING btree (holding_id);


--
-- Name: idx_movements_time; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_movements_time ON public.holding_movements USING btree (movement_time DESC);


--
-- Name: idx_paddy_batches_owner_party_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_paddy_batches_owner_party_id ON public.paddy_batches USING btree (owner_party_id);


--
-- Name: idx_paddy_batches_production_request; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_paddy_batches_production_request ON public.paddy_batches USING btree (production_request_date);


--
-- Name: idx_paddy_intakes_batti_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_paddy_intakes_batti_id ON public.paddy_intakes USING btree (batti_id);


--
-- Name: idx_paddy_intakes_paddy_silo_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_paddy_intakes_paddy_silo_id ON public.paddy_intakes USING btree (paddy_silo_id);


--
-- Name: idx_paddy_issued_auto_issued; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_paddy_issued_auto_issued ON public.paddy_issued_for_production USING btree (auto_issued);


--
-- Name: idx_paddy_issued_batch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_paddy_issued_batch_id ON public.paddy_issued_for_production USING btree (batch_id);


--
-- Name: idx_paddy_issued_drying_event; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_paddy_issued_drying_event ON public.paddy_issued_for_production USING btree (drying_event_id);


--
-- Name: idx_paddy_issued_is_reversed; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_paddy_issued_is_reversed ON public.paddy_issued_for_production USING btree (is_reversed);


--
-- Name: idx_parties_default_collection_category; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_parties_default_collection_category ON public.parties USING btree (default_collection_category);


--
-- Name: idx_pending_issue_activity_by_session; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_pending_issue_activity_by_session ON public.pending_issue_activity_states USING btree (drying_session_id);


--
-- Name: idx_pending_issue_activity_by_storage_place; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_pending_issue_activity_by_storage_place ON public.pending_issue_activity_states USING btree (storage_place_id);


--
-- Name: idx_plant_batch_source_allocations_batch; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_plant_batch_source_allocations_batch ON public.plant_batch_source_allocations USING btree (plant_batch_id, created_at);


--
-- Name: idx_plant_batch_source_allocations_source; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_plant_batch_source_allocations_source ON public.plant_batch_source_allocations USING btree (source_silo_id, source_batch_id);


--
-- Name: idx_polishing_batch_destinations_batch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_polishing_batch_destinations_batch_id ON public.polishing_batch_destinations USING btree (polishing_batch_id);


--
-- Name: idx_polishing_batch_destinations_final_rice_silo_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_polishing_batch_destinations_final_rice_silo_id ON public.polishing_batch_destinations USING btree (final_rice_silo_id);


--
-- Name: idx_polishing_batch_destinations_remaining_qty; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_polishing_batch_destinations_remaining_qty ON public.polishing_batch_destinations USING btree (remaining_qty_qtl);


--
-- Name: idx_polishing_batch_polishers_batch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_polishing_batch_polishers_batch_id ON public.polishing_batch_polishers USING btree (polishing_batch_id);


--
-- Name: idx_polishing_batch_polishers_polisher_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_polishing_batch_polishers_polisher_id ON public.polishing_batch_polishers USING btree (polisher_id);


--
-- Name: idx_polishing_batches_rice_batch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_polishing_batches_rice_batch_id ON public.polishing_batches USING btree (rice_batch_id);


--
-- Name: idx_polishing_batches_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_polishing_batches_status ON public.polishing_batches USING btree (status);


--
-- Name: idx_polishing_runs_batch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_polishing_runs_batch_id ON public.polishing_runs USING btree (polishing_batch_id);


--
-- Name: idx_polishing_runs_rice_batch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_polishing_runs_rice_batch_id ON public.polishing_runs USING btree (rice_batch_id);


--
-- Name: idx_process_cycle_history_lineage; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_process_cycle_history_lineage ON public.process_cycle_history USING btree (lineage_key, cycle_number, started_at);


--
-- Name: idx_process_cycle_history_physical_place; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_process_cycle_history_physical_place ON public.process_cycle_history USING btree (physical_place_id, cycle_number, started_at);


--
-- Name: idx_rice_batches_mill_issued_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_rice_batches_mill_issued_id ON public.rice_batches USING btree (mill_issued_id);


--
-- Name: idx_rice_batches_rice_silo_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_rice_batches_rice_silo_id ON public.rice_batches USING btree (rice_silo_id);


--
-- Name: idx_sales_party_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_sales_party_id ON public.sales USING btree (party_id);


--
-- Name: idx_storage_activity_events_destination_place; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_storage_activity_events_destination_place ON public.storage_activity_events USING btree (destination_place_id, event_at DESC);


--
-- Name: idx_storage_activity_events_latest_place; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_storage_activity_events_latest_place ON public.storage_activity_events USING btree (physical_place_id, event_at DESC, created_at DESC, id DESC);


--
-- Name: idx_storage_activity_events_operation; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_storage_activity_events_operation ON public.storage_activity_events USING btree (workflow_type, workflow_id);


--
-- Name: idx_storage_activity_events_source_place; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_storage_activity_events_source_place ON public.storage_activity_events USING btree (source_place_id, event_at DESC);


--
-- Name: idx_storage_location_locks_workflow; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_storage_location_locks_workflow ON public.storage_location_locks USING btree (workflow_type, workflow_id);


--
-- Name: idx_storage_places_dryer_operating_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_storage_places_dryer_operating_status ON public.storage_places USING btree (dryer_operating_status);


--
-- Name: idx_storage_places_drying_completed_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_storage_places_drying_completed_at ON public.storage_places USING btree (drying_completed_at);


--
-- Name: idx_storage_places_drying_session_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_storage_places_drying_session_id ON public.storage_places USING btree (drying_session_id);


--
-- Name: idx_storage_places_drying_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_storage_places_drying_status ON public.storage_places USING btree (drying_status);


--
-- Name: idx_storage_places_unloading_qty; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_storage_places_unloading_qty ON public.storage_places USING btree (unloading_qty);


--
-- Name: interest_calculations_loan_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX interest_calculations_loan_idx ON public.interest_calculations USING btree (loan_id, due_date DESC);


--
-- Name: paddy_production_issues_batch_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX paddy_production_issues_batch_idx ON public.paddy_production_issues USING btree (batch_id, created_at DESC);


--
-- Name: polishing_runs_process_date_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX polishing_runs_process_date_idx ON public.polishing_runs USING btree (process_date);


--
-- Name: polishing_runs_production_run_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX polishing_runs_production_run_id_idx ON public.polishing_runs USING btree (production_run_id);


--
-- Name: polishing_runs_rice_silo_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX polishing_runs_rice_silo_id_idx ON public.polishing_runs USING btree (rice_silo_id);


--
-- Name: polishing_runs_user_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX polishing_runs_user_id_idx ON public.polishing_runs USING btree (user_id);


--
-- Name: push_subscriptions_user_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX push_subscriptions_user_id_idx ON public.push_subscriptions USING btree (user_id);


--
-- Name: rice_sales_party_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX rice_sales_party_id_idx ON public.rice_sales USING btree (party_id);


--
-- Name: rice_sales_production_run_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX rice_sales_production_run_id_idx ON public.rice_sales USING btree (production_run_id);


--
-- Name: rice_sales_sale_date_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX rice_sales_sale_date_idx ON public.rice_sales USING btree (sale_date);


--
-- Name: rice_sales_user_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX rice_sales_user_id_idx ON public.rice_sales USING btree (user_id);


--
-- Name: sales_batch_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX sales_batch_idx ON public.sales USING btree (batch_id);


--
-- Name: sp_batch_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX sp_batch_idx ON public.supplier_payments USING btree (batch_id);


--
-- Name: transaction_audit_actor_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX transaction_audit_actor_idx ON public.transaction_audit_log USING btree (actor_id, created_at DESC);


--
-- Name: transaction_audit_record_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX transaction_audit_record_idx ON public.transaction_audit_log USING btree (record_type, record_id, created_at DESC);


--
-- Name: uq_cooker_holding_entries_open_batch; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_cooker_holding_entries_open_batch ON public.cooker_holding_entries USING btree (cooker_id, plant_batch_id) WHERE (status = 'open'::text);


--
-- Name: uq_dryer_holding_entries_open_batch; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_dryer_holding_entries_open_batch ON public.dryer_holding_entries USING btree (dryer_id, plant_batch_id) WHERE (status = 'open'::text);


--
-- Name: uq_plant_batches_allocation_identity; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_plant_batches_allocation_identity ON public.plant_batches USING btree (allocation_identity_key) WHERE (allocation_identity_key IS NOT NULL);


--
-- Name: active_unload_batches active_unload_batch_activity_events; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER active_unload_batch_activity_events AFTER UPDATE OF status ON public.active_unload_batches FOR EACH ROW EXECUTE FUNCTION public.write_completed_dryer_transfer_activity_events();


--
-- Name: collections audit_collection_del; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER audit_collection_del AFTER DELETE ON public.collections FOR EACH ROW EXECUTE FUNCTION public.tr_audit_collection();


--
-- Name: collections audit_collection_ins; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER audit_collection_ins AFTER INSERT ON public.collections FOR EACH ROW EXECUTE FUNCTION public.tr_audit_collection();


--
-- Name: collections audit_collection_upd; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER audit_collection_upd AFTER UPDATE ON public.collections FOR EACH ROW EXECUTE FUNCTION public.tr_audit_collection();


--
-- Name: expenses audit_expense_del; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER audit_expense_del AFTER DELETE ON public.expenses FOR EACH ROW EXECUTE FUNCTION public.tr_audit_expense();


--
-- Name: expenses audit_expense_ins; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER audit_expense_ins AFTER INSERT ON public.expenses FOR EACH ROW EXECUTE FUNCTION public.tr_audit_expense();


--
-- Name: expenses audit_expense_upd; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER audit_expense_upd AFTER UPDATE ON public.expenses FOR EACH ROW EXECUTE FUNCTION public.tr_audit_expense();


--
-- Name: loans audit_loan_del; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER audit_loan_del AFTER DELETE ON public.loans FOR EACH ROW EXECUTE FUNCTION public.tr_audit_loan();


--
-- Name: loans audit_loan_ins; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER audit_loan_ins AFTER INSERT ON public.loans FOR EACH ROW EXECUTE FUNCTION public.tr_audit_loan();


--
-- Name: loans audit_loan_upd; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER audit_loan_upd AFTER UPDATE ON public.loans FOR EACH ROW EXECUTE FUNCTION public.tr_audit_loan();


--
-- Name: parties audit_party_ins; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER audit_party_ins BEFORE INSERT ON public.parties FOR EACH ROW EXECUTE FUNCTION public.tr_audit_party();


--
-- Name: parties audit_party_upd; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER audit_party_upd BEFORE UPDATE ON public.parties FOR EACH ROW EXECUTE FUNCTION public.tr_audit_party();


--
-- Name: sales audit_sale_del; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER audit_sale_del AFTER DELETE ON public.sales FOR EACH ROW EXECUTE FUNCTION public.tr_audit_sale();


--
-- Name: sales audit_sale_ins; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER audit_sale_ins AFTER INSERT ON public.sales FOR EACH ROW EXECUTE FUNCTION public.tr_audit_sale();


--
-- Name: sales audit_sale_upd; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER audit_sale_upd AFTER UPDATE ON public.sales FOR EACH ROW EXECUTE FUNCTION public.tr_audit_sale();


--
-- Name: paddy_batches batch_audit_del; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER batch_audit_del AFTER DELETE ON public.paddy_batches FOR EACH ROW EXECUTE FUNCTION public.tr_audit_batch();


--
-- Name: paddy_batches batch_audit_ins; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER batch_audit_ins AFTER INSERT ON public.paddy_batches FOR EACH ROW EXECUTE FUNCTION public.tr_audit_batch();


--
-- Name: paddy_intakes batch_audit_intake; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER batch_audit_intake AFTER INSERT ON public.paddy_intakes FOR EACH ROW EXECUTE FUNCTION public.tr_audit_intake();


--
-- Name: procurements batch_audit_proc; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER batch_audit_proc AFTER INSERT ON public.procurements FOR EACH ROW EXECUTE FUNCTION public.tr_audit_proc();


--
-- Name: production_runs batch_audit_prod; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER batch_audit_prod AFTER INSERT ON public.production_runs FOR EACH ROW EXECUTE FUNCTION public.tr_audit_prod();


--
-- Name: paddy_batches batch_audit_upd; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER batch_audit_upd AFTER UPDATE ON public.paddy_batches FOR EACH ROW EXECUTE FUNCTION public.tr_audit_batch();


--
-- Name: dried_plant_batches reconcile_dryer_after_dried_batch_change; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER reconcile_dryer_after_dried_batch_change AFTER INSERT OR UPDATE OF total_quantity, unloaded_quantity, remaining_quantity ON public.dried_plant_batches FOR EACH ROW EXECUTE FUNCTION public.trg_reconcile_dryer_after_dried_batch_change();


--
-- Name: storage_places storage_place_lifecycle_timestamps; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER storage_place_lifecycle_timestamps BEFORE UPDATE OF activity_status, loading_started_at ON public.storage_places FOR EACH ROW EXECUTE FUNCTION public.set_storage_place_lifecycle_timestamps();


--
-- Name: production_runs tr_audit_prod_update; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER tr_audit_prod_update AFTER UPDATE ON public.production_runs FOR EACH ROW EXECUTE FUNCTION public.tr_audit_prod_update();


--
-- Name: sales tr_audit_sale; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER tr_audit_sale AFTER INSERT ON public.sales FOR EACH ROW WHEN ((new.batch_id IS NOT NULL)) EXECUTE FUNCTION public.tr_audit_sale();


--
-- Name: production_runs tr_log_production_run_add; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER tr_log_production_run_add AFTER INSERT ON public.production_runs FOR EACH ROW WHEN ((new.paddy_issued_for_production_id IS NOT NULL)) EXECUTE FUNCTION public.tr_log_production_run_added();


--
-- Name: paddy_batches trg_b_u; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_b_u BEFORE UPDATE ON public.paddy_batches FOR EACH ROW EXECUTE FUNCTION public.touch_updated_at();


--
-- Name: paddy_batches trg_batch_inv; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_batch_inv AFTER INSERT ON public.paddy_batches FOR EACH ROW EXECUTE FUNCTION public.batch_add_inv();


--
-- Name: paddy_batches trg_batch_oblig; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_batch_oblig AFTER INSERT ON public.paddy_batches FOR EACH ROW EXECUTE FUNCTION public.create_govt_obligation_for_batch();


--
-- Name: paddy_batches trg_batch_upd; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_batch_upd AFTER UPDATE ON public.paddy_batches FOR EACH ROW EXECUTE FUNCTION public.batch_update_inv();


--
-- Name: customers trg_c_u; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_c_u BEFORE UPDATE ON public.customers FOR EACH ROW EXECUTE FUNCTION public.touch_updated_at();


--
-- Name: collections trg_coll; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_coll AFTER INSERT ON public.collections FOR EACH ROW EXECUTE FUNCTION public.coll_apply();


--
-- Name: cooked_plant_batches trg_copy_cooker_batch_source_lineage; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_copy_cooker_batch_source_lineage AFTER INSERT ON public.cooked_plant_batches FOR EACH ROW EXECUTE FUNCTION public.copy_cooker_batch_source_lineage();


--
-- Name: dried_plant_batches trg_dried_batch_remaining_qty; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_dried_batch_remaining_qty BEFORE INSERT OR UPDATE ON public.dried_plant_batches FOR EACH ROW EXECUTE FUNCTION public.update_dried_batch_remaining_quantity();


--
-- Name: dryer_runs trg_dryer_runs_plant_batch; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_dryer_runs_plant_batch BEFORE INSERT OR UPDATE OF dryer_id, plant_batch_id ON public.dryer_runs FOR EACH ROW EXECUTE FUNCTION public.set_dryer_run_plant_batch_id();


--
-- Name: cooker_operations trg_guard_cooker_destination_metadata; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_guard_cooker_destination_metadata BEFORE INSERT ON public.cooker_operations FOR EACH ROW EXECUTE FUNCTION public.guard_cooker_destination_metadata();


--
-- Name: drying_events trg_guard_direct_dryer_unload_locations; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_guard_direct_dryer_unload_locations BEFORE INSERT ON public.drying_events FOR EACH ROW EXECUTE FUNCTION public.guard_direct_dryer_unload_locations();


--
-- Name: paddy_intakes trg_guard_intake_storage_locations; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_guard_intake_storage_locations BEFORE UPDATE OF unload_completed_at ON public.paddy_intakes FOR EACH ROW EXECUTE FUNCTION public.guard_intake_storage_locations();


--
-- Name: drying_events trg_link_dryer_unload_event_to_dried_batch; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_link_dryer_unload_event_to_dried_batch BEFORE INSERT ON public.drying_events FOR EACH ROW EXECUTE FUNCTION public.link_dryer_unload_event_to_dried_batch();


--
-- Name: loans trg_loans_u; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_loans_u BEFORE UPDATE ON public.loans FOR EACH ROW EXECUTE FUNCTION public.touch_updated_at();


--
-- Name: active_unload_destinations trg_lock_active_unload_destination; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_lock_active_unload_destination AFTER INSERT ON public.active_unload_destinations FOR EACH ROW EXECUTE FUNCTION public.lock_active_unload_destination();


--
-- Name: cooker_operation_sources trg_lock_cooker_operation_source; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_lock_cooker_operation_source AFTER INSERT ON public.cooker_operation_sources FOR EACH ROW EXECUTE FUNCTION public.lock_cooker_operation_source();


--
-- Name: cooker_unload_destinations trg_lock_cooker_unload_destination; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_lock_cooker_unload_destination AFTER INSERT ON public.cooker_unload_destinations FOR EACH ROW EXECUTE FUNCTION public.lock_cooker_unload_destination();


--
-- Name: parties trg_parties_u; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_parties_u BEFORE UPDATE ON public.parties FOR EACH ROW EXECUTE FUNCTION public.touch_updated_at();


--
-- Name: polishing_batches trg_pb_u; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_pb_u BEFORE UPDATE ON public.polishing_batches FOR EACH ROW EXECUTE FUNCTION public.touch_updated_at();


--
-- Name: procurements trg_pr_out; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_pr_out AFTER INSERT ON public.procurements FOR EACH ROW EXECUTE FUNCTION public.proc_outstanding();


--
-- Name: production_runs trg_prod_apply; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_prod_apply AFTER INSERT ON public.production_runs FOR EACH ROW EXECUTE FUNCTION public.prod_apply();


--
-- Name: rice_batches trg_rb_u; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_rb_u BEFORE UPDATE ON public.rice_batches FOR EACH ROW EXECUTE FUNCTION public.touch_updated_at();


--
-- Name: cooker_runs trg_record_cooker_process_cycle; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_record_cooker_process_cycle AFTER INSERT ON public.cooker_runs FOR EACH ROW EXECUTE FUNCTION public.record_cooker_process_cycle();


--
-- Name: dryer_runs trg_record_dryer_process_cycle; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_record_dryer_process_cycle AFTER INSERT ON public.dryer_runs FOR EACH ROW EXECUTE FUNCTION public.record_dryer_process_cycle();


--
-- Name: paddy_batches trg_record_intake_process_activity; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_record_intake_process_activity AFTER UPDATE OF process ON public.paddy_batches FOR EACH ROW EXECUTE FUNCTION public.record_intake_process_activity();


--
-- Name: production_runs trg_record_issue_to_production_activity_event; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_record_issue_to_production_activity_event AFTER INSERT ON public.production_runs FOR EACH ROW WHEN ((new.paddy_silo_id IS NOT NULL)) EXECUTE FUNCTION public.record_issue_to_production_activity_event();


--
-- Name: suppliers trg_s_u; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_s_u BEFORE UPDATE ON public.suppliers FOR EACH ROW EXECUTE FUNCTION public.touch_updated_at();


--
-- Name: sales trg_sales_apply; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_sales_apply AFTER INSERT ON public.sales FOR EACH ROW EXECUTE FUNCTION public.sales_apply();


--
-- Name: supplier_payments trg_sp; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_sp AFTER INSERT ON public.supplier_payments FOR EACH ROW EXECUTE FUNCTION public.sp_apply();


--
-- Name: active_unload_batches trg_sync_active_unload_storage_lock; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_sync_active_unload_storage_lock AFTER INSERT OR UPDATE OF status ON public.active_unload_batches FOR EACH ROW EXECUTE FUNCTION public.sync_active_unload_storage_lock();


--
-- Name: active_unload_batches trg_sync_completed_dryer_unload_metadata; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_sync_completed_dryer_unload_metadata AFTER UPDATE OF status ON public.active_unload_batches FOR EACH ROW EXECUTE FUNCTION public.sync_completed_dryer_unload_metadata();


--
-- Name: cooker_operation_sources trg_sync_cooker_allocation_lineage; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_sync_cooker_allocation_lineage AFTER INSERT OR UPDATE OF plant_batch_id ON public.cooker_operation_sources FOR EACH ROW EXECUTE FUNCTION public.sync_cooker_allocation_lineage();


--
-- Name: cooker_operations trg_sync_cooker_issue_destination_activity; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_sync_cooker_issue_destination_activity AFTER INSERT ON public.cooker_operations FOR EACH ROW WHEN (((new.status = 'issued'::text) AND (new.transfer_completed_at IS NULL))) EXECUTE FUNCTION public.sync_cooker_issue_destination_activity();


--
-- Name: cooker_operation_sources trg_sync_cooker_issue_source_activity; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_sync_cooker_issue_source_activity AFTER INSERT ON public.cooker_operation_sources FOR EACH ROW EXECUTE FUNCTION public.sync_cooker_issue_source_activity();


--
-- Name: cooker_operations trg_sync_cooker_operation_storage_lock; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_sync_cooker_operation_storage_lock AFTER INSERT OR UPDATE OF transfer_completed_at ON public.cooker_operations FOR EACH ROW EXECUTE FUNCTION public.sync_cooker_operation_storage_lock();


--
-- Name: cooker_runs trg_sync_cooker_process_cycle_end; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_sync_cooker_process_cycle_end AFTER UPDATE OF ended_at ON public.cooker_runs FOR EACH ROW EXECUTE FUNCTION public.sync_process_cycle_history_end();


--
-- Name: cooker_unload_batches trg_sync_cooker_unload_storage_lock; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_sync_cooker_unload_storage_lock AFTER INSERT OR UPDATE OF status ON public.cooker_unload_batches FOR EACH ROW EXECUTE FUNCTION public.sync_cooker_unload_storage_lock();


--
-- Name: dryer_runs trg_sync_dryer_process_cycle_end; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_sync_dryer_process_cycle_end AFTER UPDATE OF ended_at ON public.dryer_runs FOR EACH ROW EXECUTE FUNCTION public.sync_process_cycle_history_end();


--
-- Name: drying_events trg_sync_dryer_unload_silo_metadata; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_sync_dryer_unload_silo_metadata AFTER INSERT OR UPDATE OF status, process, variety, unload_silo_id ON public.drying_events FOR EACH ROW EXECUTE FUNCTION public.sync_dryer_unload_silo_metadata();


--
-- Name: drying_events trg_sync_drying_event_storage_lock; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_sync_drying_event_storage_lock AFTER INSERT OR UPDATE OF status ON public.drying_events FOR EACH ROW EXECUTE FUNCTION public.sync_drying_event_storage_lock();


--
-- Name: production_runs trg_update_issued_used_qty; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_update_issued_used_qty AFTER INSERT ON public.production_runs FOR EACH ROW WHEN ((new.paddy_issued_for_production_id IS NOT NULL)) EXECUTE FUNCTION public.update_issued_used_qty();


--
-- Name: active_unload_batches active_unload_batches_dried_plant_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.active_unload_batches
    ADD CONSTRAINT active_unload_batches_dried_plant_batch_id_fkey FOREIGN KEY (dried_plant_batch_id) REFERENCES public.dried_plant_batches(id) ON DELETE CASCADE;


--
-- Name: active_unload_batches active_unload_batches_dryer_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.active_unload_batches
    ADD CONSTRAINT active_unload_batches_dryer_id_fkey FOREIGN KEY (dryer_id) REFERENCES public.storage_places(id) ON DELETE CASCADE;


--
-- Name: active_unload_destinations active_unload_destinations_active_unload_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.active_unload_destinations
    ADD CONSTRAINT active_unload_destinations_active_unload_batch_id_fkey FOREIGN KEY (active_unload_batch_id) REFERENCES public.active_unload_batches(id) ON DELETE CASCADE;


--
-- Name: active_unload_destinations active_unload_destinations_target_silo_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.active_unload_destinations
    ADD CONSTRAINT active_unload_destinations_target_silo_id_fkey FOREIGN KEY (target_silo_id) REFERENCES public.storage_places(id) ON DELETE CASCADE;


--
-- Name: analysis_records analysis_records_created_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--




--
-- Name: analysis_records analysis_records_dried_plant_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.analysis_records
    ADD CONSTRAINT analysis_records_dried_plant_batch_id_fkey FOREIGN KEY (dried_plant_batch_id) REFERENCES public.dried_plant_batches(id) ON DELETE SET NULL;


--
-- Name: analysis_records analysis_records_plant_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.analysis_records
    ADD CONSTRAINT analysis_records_plant_batch_id_fkey FOREIGN KEY (plant_batch_id) REFERENCES public.plant_batches(id) ON DELETE SET NULL;


--
-- Name: analysis_records analysis_records_updated_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--




--
-- Name: batch_audit_log batch_audit_log_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.batch_audit_log
    ADD CONSTRAINT batch_audit_log_batch_id_fkey FOREIGN KEY (batch_id) REFERENCES public.paddy_batches(id) ON DELETE CASCADE;


--
-- Name: collections collections_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.collections
    ADD CONSTRAINT collections_batch_id_fkey FOREIGN KEY (batch_id) REFERENCES public.paddy_batches(id) ON DELETE SET NULL;


--
-- Name: collections collections_created_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--




--
-- Name: collections collections_customer_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.collections
    ADD CONSTRAINT collections_customer_id_fkey FOREIGN KEY (customer_id) REFERENCES public.customers(id);


--
-- Name: collections collections_party_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.collections
    ADD CONSTRAINT collections_party_id_fkey FOREIGN KEY (party_id) REFERENCES public.parties(id) ON DELETE SET NULL;


--
-- Name: cooked_plant_batch_sources cooked_plant_batch_sources_cooked_plant_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cooked_plant_batch_sources
    ADD CONSTRAINT cooked_plant_batch_sources_cooked_plant_batch_id_fkey FOREIGN KEY (cooked_plant_batch_id) REFERENCES public.cooked_plant_batches(id) ON DELETE CASCADE;


--
-- Name: cooked_plant_batch_sources cooked_plant_batch_sources_dried_plant_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cooked_plant_batch_sources
    ADD CONSTRAINT cooked_plant_batch_sources_dried_plant_batch_id_fkey FOREIGN KEY (dried_plant_batch_id) REFERENCES public.dried_plant_batches(id) ON DELETE RESTRICT;


--
-- Name: cooked_plant_batch_sources cooked_plant_batch_sources_paddy_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cooked_plant_batch_sources
    ADD CONSTRAINT cooked_plant_batch_sources_paddy_batch_id_fkey FOREIGN KEY (paddy_batch_id) REFERENCES public.paddy_batches(id) ON DELETE RESTRICT;


--
-- Name: cooked_plant_batch_sources cooked_plant_batch_sources_plant_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cooked_plant_batch_sources
    ADD CONSTRAINT cooked_plant_batch_sources_plant_batch_id_fkey FOREIGN KEY (plant_batch_id) REFERENCES public.plant_batches(id) ON DELETE RESTRICT;


--
-- Name: cooked_plant_batch_sources cooked_plant_batch_sources_source_paddy_silo_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cooked_plant_batch_sources
    ADD CONSTRAINT cooked_plant_batch_sources_source_paddy_silo_id_fkey FOREIGN KEY (source_paddy_silo_id) REFERENCES public.storage_places(id) ON DELETE RESTRICT;


--
-- Name: cooked_plant_batches cooked_plant_batches_cooker_operation_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cooked_plant_batches
    ADD CONSTRAINT cooked_plant_batches_cooker_operation_id_fkey FOREIGN KEY (cooker_operation_id) REFERENCES public.cooker_operations(id) ON DELETE RESTRICT;


--
-- Name: cooked_plant_batches cooked_plant_batches_cooker_plant_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cooked_plant_batches
    ADD CONSTRAINT cooked_plant_batches_cooker_plant_batch_id_fkey FOREIGN KEY (cooker_plant_batch_id) REFERENCES public.cooker_plant_batches(id) ON DELETE SET NULL;


--
-- Name: cooked_plant_batches cooked_plant_batches_dried_plant_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cooked_plant_batches
    ADD CONSTRAINT cooked_plant_batches_dried_plant_batch_id_fkey FOREIGN KEY (dried_plant_batch_id) REFERENCES public.dried_plant_batches(id) ON DELETE RESTRICT;


--
-- Name: cooked_plant_batches cooked_plant_batches_paddy_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cooked_plant_batches
    ADD CONSTRAINT cooked_plant_batches_paddy_batch_id_fkey FOREIGN KEY (paddy_batch_id) REFERENCES public.paddy_batches(id) ON DELETE RESTRICT;


--
-- Name: cooker_analysis_records cooker_analysis_records_cooked_plant_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cooker_analysis_records
    ADD CONSTRAINT cooker_analysis_records_cooked_plant_batch_id_fkey FOREIGN KEY (cooked_plant_batch_id) REFERENCES public.cooked_plant_batches(id) ON DELETE CASCADE;


--
-- Name: cooker_analysis_records cooker_analysis_records_cooker_operation_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cooker_analysis_records
    ADD CONSTRAINT cooker_analysis_records_cooker_operation_id_fkey FOREIGN KEY (cooker_operation_id) REFERENCES public.cooker_operations(id) ON DELETE CASCADE;


--
-- Name: cooker_analysis_records cooker_analysis_records_cooker_plant_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cooker_analysis_records
    ADD CONSTRAINT cooker_analysis_records_cooker_plant_batch_id_fkey FOREIGN KEY (cooker_plant_batch_id) REFERENCES public.cooker_plant_batches(id) ON DELETE CASCADE;


--
-- Name: cooker_analysis_records cooker_analysis_records_created_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--




--
-- Name: cooker_holding_entries cooker_holding_entries_cooker_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cooker_holding_entries
    ADD CONSTRAINT cooker_holding_entries_cooker_id_fkey FOREIGN KEY (cooker_id) REFERENCES public.storage_places(id) ON DELETE RESTRICT;


--
-- Name: cooker_holding_entries cooker_holding_entries_plant_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cooker_holding_entries
    ADD CONSTRAINT cooker_holding_entries_plant_batch_id_fkey FOREIGN KEY (plant_batch_id) REFERENCES public.plant_batches(id) ON DELETE RESTRICT;


--
-- Name: cooker_operation_destinations cooker_operation_destinations_cooker_operation_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cooker_operation_destinations
    ADD CONSTRAINT cooker_operation_destinations_cooker_operation_id_fkey FOREIGN KEY (cooker_operation_id) REFERENCES public.cooker_operations(id) ON DELETE CASCADE;


--
-- Name: cooker_operation_destinations cooker_operation_destinations_destination_silo_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cooker_operation_destinations
    ADD CONSTRAINT cooker_operation_destinations_destination_silo_id_fkey FOREIGN KEY (destination_silo_id) REFERENCES public.storage_places(id) ON DELETE RESTRICT;


--
-- Name: cooker_operation_sources cooker_operation_sources_cooker_operation_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cooker_operation_sources
    ADD CONSTRAINT cooker_operation_sources_cooker_operation_id_fkey FOREIGN KEY (cooker_operation_id) REFERENCES public.cooker_operations(id) ON DELETE CASCADE;


--
-- Name: cooker_operation_sources cooker_operation_sources_dried_plant_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cooker_operation_sources
    ADD CONSTRAINT cooker_operation_sources_dried_plant_batch_id_fkey FOREIGN KEY (dried_plant_batch_id) REFERENCES public.dried_plant_batches(id) ON DELETE RESTRICT;


--
-- Name: cooker_operation_sources cooker_operation_sources_paddy_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cooker_operation_sources
    ADD CONSTRAINT cooker_operation_sources_paddy_batch_id_fkey FOREIGN KEY (paddy_batch_id) REFERENCES public.paddy_batches(id) ON DELETE RESTRICT;


--
-- Name: cooker_operation_sources cooker_operation_sources_paddy_issued_for_production_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cooker_operation_sources
    ADD CONSTRAINT cooker_operation_sources_paddy_issued_for_production_id_fkey FOREIGN KEY (paddy_issued_for_production_id) REFERENCES public.paddy_issued_for_production(id) ON DELETE SET NULL;


--
-- Name: cooker_operation_sources cooker_operation_sources_plant_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cooker_operation_sources
    ADD CONSTRAINT cooker_operation_sources_plant_batch_id_fkey FOREIGN KEY (plant_batch_id) REFERENCES public.plant_batches(id) ON DELETE RESTRICT;


--
-- Name: cooker_operation_sources cooker_operation_sources_source_paddy_silo_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cooker_operation_sources
    ADD CONSTRAINT cooker_operation_sources_source_paddy_silo_id_fkey FOREIGN KEY (source_paddy_silo_id) REFERENCES public.storage_places(id) ON DELETE RESTRICT;


--
-- Name: cooker_operations cooker_operations_cooker_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cooker_operations
    ADD CONSTRAINT cooker_operations_cooker_id_fkey FOREIGN KEY (cooker_id) REFERENCES public.storage_places(id) ON DELETE RESTRICT;


--
-- Name: cooker_operations cooker_operations_dried_plant_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cooker_operations
    ADD CONSTRAINT cooker_operations_dried_plant_batch_id_fkey FOREIGN KEY (dried_plant_batch_id) REFERENCES public.dried_plant_batches(id) ON DELETE RESTRICT;


--
-- Name: cooker_operations cooker_operations_paddy_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cooker_operations
    ADD CONSTRAINT cooker_operations_paddy_batch_id_fkey FOREIGN KEY (paddy_batch_id) REFERENCES public.paddy_batches(id) ON DELETE RESTRICT;


--
-- Name: cooker_operations cooker_operations_paddy_issued_for_production_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cooker_operations
    ADD CONSTRAINT cooker_operations_paddy_issued_for_production_id_fkey FOREIGN KEY (paddy_issued_for_production_id) REFERENCES public.paddy_issued_for_production(id) ON DELETE SET NULL;


--
-- Name: cooker_operations cooker_operations_plant_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cooker_operations
    ADD CONSTRAINT cooker_operations_plant_batch_id_fkey FOREIGN KEY (plant_batch_id) REFERENCES public.plant_batches(id) ON DELETE SET NULL;


--
-- Name: cooker_operations cooker_operations_source_paddy_silo_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cooker_operations
    ADD CONSTRAINT cooker_operations_source_paddy_silo_id_fkey FOREIGN KEY (source_paddy_silo_id) REFERENCES public.storage_places(id) ON DELETE RESTRICT;


--
-- Name: cooker_plant_batches cooker_plant_batches_cooker_operation_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cooker_plant_batches
    ADD CONSTRAINT cooker_plant_batches_cooker_operation_id_fkey FOREIGN KEY (cooker_operation_id) REFERENCES public.cooker_operations(id) ON DELETE CASCADE;


--
-- Name: cooker_runs cooker_runs_cooker_operation_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cooker_runs
    ADD CONSTRAINT cooker_runs_cooker_operation_id_fkey FOREIGN KEY (cooker_operation_id) REFERENCES public.cooker_operations(id) ON DELETE CASCADE;


--
-- Name: cooker_unload_batches cooker_unload_batches_cooked_plant_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cooker_unload_batches
    ADD CONSTRAINT cooker_unload_batches_cooked_plant_batch_id_fkey FOREIGN KEY (cooked_plant_batch_id) REFERENCES public.cooked_plant_batches(id) ON DELETE CASCADE;


--
-- Name: cooker_unload_batches cooker_unload_batches_cooker_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cooker_unload_batches
    ADD CONSTRAINT cooker_unload_batches_cooker_id_fkey FOREIGN KEY (cooker_id) REFERENCES public.storage_places(id) ON DELETE RESTRICT;


--
-- Name: cooker_unload_batches cooker_unload_batches_cooker_operation_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cooker_unload_batches
    ADD CONSTRAINT cooker_unload_batches_cooker_operation_id_fkey FOREIGN KEY (cooker_operation_id) REFERENCES public.cooker_operations(id) ON DELETE CASCADE;


--
-- Name: cooker_unload_destinations cooker_unload_destinations_cooker_unload_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cooker_unload_destinations
    ADD CONSTRAINT cooker_unload_destinations_cooker_unload_batch_id_fkey FOREIGN KEY (cooker_unload_batch_id) REFERENCES public.cooker_unload_batches(id) ON DELETE CASCADE;


--
-- Name: cooker_unload_destinations cooker_unload_destinations_target_silo_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cooker_unload_destinations
    ADD CONSTRAINT cooker_unload_destinations_target_silo_id_fkey FOREIGN KEY (target_silo_id) REFERENCES public.storage_places(id) ON DELETE RESTRICT;


--
-- Name: dried_plant_batch_sources dried_plant_batch_sources_dried_plant_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dried_plant_batch_sources
    ADD CONSTRAINT dried_plant_batch_sources_dried_plant_batch_id_fkey FOREIGN KEY (dried_plant_batch_id) REFERENCES public.dried_plant_batches(id) ON DELETE CASCADE;


--
-- Name: dried_plant_batch_sources dried_plant_batch_sources_dryer_run_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dried_plant_batch_sources
    ADD CONSTRAINT dried_plant_batch_sources_dryer_run_id_fkey FOREIGN KEY (dryer_run_id) REFERENCES public.dryer_runs(id) ON DELETE CASCADE;


--
-- Name: dried_plant_batch_sources dried_plant_batch_sources_plant_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dried_plant_batch_sources
    ADD CONSTRAINT dried_plant_batch_sources_plant_batch_id_fkey FOREIGN KEY (plant_batch_id) REFERENCES public.plant_batches(id) ON DELETE CASCADE;


--
-- Name: dried_plant_batches dried_plant_batches_dryer_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dried_plant_batches
    ADD CONSTRAINT dried_plant_batches_dryer_id_fkey FOREIGN KEY (dryer_id) REFERENCES public.storage_places(id) ON DELETE CASCADE;


--
-- Name: dried_plant_batches dried_plant_batches_dryer_run_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dried_plant_batches
    ADD CONSTRAINT dried_plant_batches_dryer_run_id_fkey FOREIGN KEY (dryer_run_id) REFERENCES public.dryer_runs(id) ON DELETE SET NULL;


--
-- Name: dryer_holding_entries dryer_holding_entries_dryer_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dryer_holding_entries
    ADD CONSTRAINT dryer_holding_entries_dryer_id_fkey FOREIGN KEY (dryer_id) REFERENCES public.storage_places(id) ON DELETE RESTRICT;


--
-- Name: dryer_holding_entries dryer_holding_entries_plant_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dryer_holding_entries
    ADD CONSTRAINT dryer_holding_entries_plant_batch_id_fkey FOREIGN KEY (plant_batch_id) REFERENCES public.plant_batches(id) ON DELETE RESTRICT;


--
-- Name: dryer_runs dryer_runs_dried_plant_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dryer_runs
    ADD CONSTRAINT dryer_runs_dried_plant_batch_id_fkey FOREIGN KEY (dried_plant_batch_id) REFERENCES public.dried_plant_batches(id) ON DELETE SET NULL;


--
-- Name: dryer_runs dryer_runs_dryer_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dryer_runs
    ADD CONSTRAINT dryer_runs_dryer_id_fkey FOREIGN KEY (dryer_id) REFERENCES public.storage_places(id) ON DELETE CASCADE;


--
-- Name: dryer_runs dryer_runs_plant_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dryer_runs
    ADD CONSTRAINT dryer_runs_plant_batch_id_fkey FOREIGN KEY (plant_batch_id) REFERENCES public.plant_batches(id) ON DELETE SET NULL;


--
-- Name: dryer_source_allocations dryer_source_allocations_plant_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dryer_source_allocations
    ADD CONSTRAINT dryer_source_allocations_plant_batch_id_fkey FOREIGN KEY (plant_batch_id) REFERENCES public.plant_batches(id) ON DELETE RESTRICT;


--
-- Name: drying_events drying_events_dried_plant_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.drying_events
    ADD CONSTRAINT drying_events_dried_plant_batch_id_fkey FOREIGN KEY (dried_plant_batch_id) REFERENCES public.dried_plant_batches(id) ON DELETE SET NULL;


--
-- Name: drying_events drying_events_dryer_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.drying_events
    ADD CONSTRAINT drying_events_dryer_id_fkey FOREIGN KEY (dryer_id) REFERENCES public.storage_places(id) ON DELETE SET NULL;


--
-- Name: drying_events drying_events_paddy_issued_for_production_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.drying_events
    ADD CONSTRAINT drying_events_paddy_issued_for_production_id_fkey FOREIGN KEY (paddy_issued_for_production_id) REFERENCES public.paddy_issued_for_production(id) ON DELETE SET NULL;


--
-- Name: drying_events drying_events_paddy_silo_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.drying_events
    ADD CONSTRAINT drying_events_paddy_silo_id_fkey FOREIGN KEY (paddy_silo_id) REFERENCES public.storage_places(id) ON DELETE SET NULL;


--
-- Name: drying_events drying_events_plant_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.drying_events
    ADD CONSTRAINT drying_events_plant_batch_id_fkey FOREIGN KEY (plant_batch_id) REFERENCES public.plant_batches(id) ON DELETE SET NULL;


--
-- Name: drying_events drying_events_unload_silo_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.drying_events
    ADD CONSTRAINT drying_events_unload_silo_id_fkey FOREIGN KEY (unload_silo_id) REFERENCES public.storage_places(id) ON DELETE SET NULL;


--
-- Name: expenses expenses_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.expenses
    ADD CONSTRAINT expenses_batch_id_fkey FOREIGN KEY (batch_id) REFERENCES public.paddy_batches(id) ON DELETE SET NULL;


--
-- Name: expenses expenses_created_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--




--
-- Name: expenses expenses_party_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.expenses
    ADD CONSTRAINT expenses_party_id_fkey FOREIGN KEY (party_id) REFERENCES public.parties(id) ON DELETE SET NULL;


--
-- Name: pending_issue_activity_states fk_storage_place; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.pending_issue_activity_states
    ADD CONSTRAINT fk_storage_place FOREIGN KEY (storage_place_id) REFERENCES public.storage_places(id) ON DELETE CASCADE;


--
-- Name: godown_lot_inventory godown_lot_inventory_godown_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.godown_lot_inventory
    ADD CONSTRAINT godown_lot_inventory_godown_id_fkey FOREIGN KEY (godown_id) REFERENCES public.storage_places(id) ON DELETE CASCADE;


--
-- Name: godown_lots godown_lots_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.godown_lots
    ADD CONSTRAINT godown_lots_batch_id_fkey FOREIGN KEY (batch_id) REFERENCES public.paddy_batches(id) ON DELETE SET NULL;


--
-- Name: godown_lots godown_lots_source_event_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.godown_lots
    ADD CONSTRAINT godown_lots_source_event_id_fkey FOREIGN KEY (source_event_id) REFERENCES public.drying_events(id) ON DELETE SET NULL;


--
-- Name: godown_lots godown_lots_storage_place_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.godown_lots
    ADD CONSTRAINT godown_lots_storage_place_id_fkey FOREIGN KEY (storage_place_id) REFERENCES public.storage_places(id) ON DELETE CASCADE;


--
-- Name: govt_obligations govt_obligations_agency_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.govt_obligations
    ADD CONSTRAINT govt_obligations_agency_id_fkey FOREIGN KEY (agency_id) REFERENCES public.govt_agencies(id);


--
-- Name: govt_obligations govt_obligations_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.govt_obligations
    ADD CONSTRAINT govt_obligations_batch_id_fkey FOREIGN KEY (batch_id) REFERENCES public.paddy_batches(id);


--
-- Name: holding_movements holding_movements_holding_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.holding_movements
    ADD CONSTRAINT holding_movements_holding_id_fkey FOREIGN KEY (holding_id) REFERENCES public.holdings(id) ON DELETE CASCADE;


--
-- Name: input_batch_timeline input_batch_timeline_actor_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--




--
-- Name: input_batch_timeline input_batch_timeline_paddy_issued_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.input_batch_timeline
    ADD CONSTRAINT input_batch_timeline_paddy_issued_id_fkey FOREIGN KEY (paddy_issued_id) REFERENCES public.paddy_issued_for_production(id) ON DELETE CASCADE;


--
-- Name: interest_calculations interest_calculations_created_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--




--
-- Name: interest_calculations interest_calculations_loan_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.interest_calculations
    ADD CONSTRAINT interest_calculations_loan_id_fkey FOREIGN KEY (loan_id) REFERENCES public.loans(id) ON DELETE CASCADE;


--
-- Name: loans loans_created_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--




--
-- Name: loans loans_party_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.loans
    ADD CONSTRAINT loans_party_id_fkey FOREIGN KEY (party_id) REFERENCES public.parties(id) ON DELETE SET NULL;


--
-- Name: mill_analysis_records mill_analysis_records_created_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--




--
-- Name: mill_analysis_records mill_analysis_records_mill_transfer_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mill_analysis_records
    ADD CONSTRAINT mill_analysis_records_mill_transfer_id_fkey FOREIGN KEY (mill_transfer_id) REFERENCES public.mill_transfers(id) ON DELETE CASCADE;


--
-- Name: mill_transfers mill_transfers_paddy_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mill_transfers
    ADD CONSTRAINT mill_transfers_paddy_batch_id_fkey FOREIGN KEY (paddy_batch_id) REFERENCES public.paddy_batches(id) ON DELETE RESTRICT;


--
-- Name: mill_transfers mill_transfers_paddy_issued_for_production_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mill_transfers
    ADD CONSTRAINT mill_transfers_paddy_issued_for_production_id_fkey FOREIGN KEY (paddy_issued_for_production_id) REFERENCES public.paddy_issued_for_production(id) ON DELETE RESTRICT;


--
-- Name: mill_transfers mill_transfers_source_event_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mill_transfers
    ADD CONSTRAINT mill_transfers_source_event_id_fkey FOREIGN KEY (source_event_id) REFERENCES public.drying_events(id) ON DELETE RESTRICT;


--
-- Name: mill_transfers mill_transfers_source_silo_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mill_transfers
    ADD CONSTRAINT mill_transfers_source_silo_id_fkey FOREIGN KEY (source_silo_id) REFERENCES public.storage_places(id) ON DELETE RESTRICT;


--
-- Name: paddy_batches paddy_batches_govt_agency_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.paddy_batches
    ADD CONSTRAINT paddy_batches_govt_agency_id_fkey FOREIGN KEY (govt_agency_id) REFERENCES public.govt_agencies(id);


--
-- Name: paddy_batches paddy_batches_owner_party_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.paddy_batches
    ADD CONSTRAINT paddy_batches_owner_party_id_fkey FOREIGN KEY (owner_party_id) REFERENCES public.parties(id) ON DELETE SET NULL;


--
-- Name: paddy_intakes paddy_intakes_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.paddy_intakes
    ADD CONSTRAINT paddy_intakes_batch_id_fkey FOREIGN KEY (batch_id) REFERENCES public.paddy_batches(id) ON DELETE CASCADE;


--
-- Name: paddy_intakes paddy_intakes_batti_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.paddy_intakes
    ADD CONSTRAINT paddy_intakes_batti_id_fkey FOREIGN KEY (batti_id) REFERENCES public.storage_places(id) ON DELETE SET NULL;


--
-- Name: paddy_intakes paddy_intakes_created_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--




--
-- Name: paddy_intakes paddy_intakes_paddy_silo_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.paddy_intakes
    ADD CONSTRAINT paddy_intakes_paddy_silo_id_fkey FOREIGN KEY (paddy_silo_id) REFERENCES public.storage_places(id) ON DELETE SET NULL;


--
-- Name: paddy_intakes paddy_intakes_truck_owner_party_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.paddy_intakes
    ADD CONSTRAINT paddy_intakes_truck_owner_party_id_fkey FOREIGN KEY (truck_owner_party_id) REFERENCES public.parties(id) ON DELETE SET NULL;


--
-- Name: paddy_issued_for_production paddy_issued_for_production_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.paddy_issued_for_production
    ADD CONSTRAINT paddy_issued_for_production_batch_id_fkey FOREIGN KEY (batch_id) REFERENCES public.paddy_batches(id) ON DELETE CASCADE;


--
-- Name: paddy_issued_for_production_delete_actions paddy_issued_for_production_d_paddy_issued_for_production__fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.paddy_issued_for_production_delete_actions
    ADD CONSTRAINT paddy_issued_for_production_d_paddy_issued_for_production__fkey FOREIGN KEY (paddy_issued_for_production_id) REFERENCES public.paddy_issued_for_production(id) ON DELETE CASCADE;


--
-- Name: paddy_issued_for_production_delete_actions paddy_issued_for_production_delete_actions_deleted_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--




--
-- Name: paddy_issued_for_production paddy_issued_for_production_deleted_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--




--
-- Name: paddy_issued_for_production paddy_issued_for_production_drying_event_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.paddy_issued_for_production
    ADD CONSTRAINT paddy_issued_for_production_drying_event_id_fkey FOREIGN KEY (drying_event_id) REFERENCES public.drying_events(id);


--
-- Name: paddy_issued_for_production paddy_issued_for_production_issued_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--




--
-- Name: paddy_production_issues paddy_production_issues_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.paddy_production_issues
    ADD CONSTRAINT paddy_production_issues_batch_id_fkey FOREIGN KEY (batch_id) REFERENCES public.paddy_batches(id) ON DELETE CASCADE;


--
-- Name: paddy_production_issues paddy_production_issues_created_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--




--
-- Name: parties parties_updated_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--




--
-- Name: plant_batch_source_allocations plant_batch_source_allocations_plant_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.plant_batch_source_allocations
    ADD CONSTRAINT plant_batch_source_allocations_plant_batch_id_fkey FOREIGN KEY (plant_batch_id) REFERENCES public.plant_batches(id) ON DELETE RESTRICT;


--
-- Name: plant_batch_source_allocations plant_batch_source_allocations_source_issue_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.plant_batch_source_allocations
    ADD CONSTRAINT plant_batch_source_allocations_source_issue_id_fkey FOREIGN KEY (source_issue_id) REFERENCES public.paddy_issued_for_production(id) ON DELETE SET NULL;


--
-- Name: plant_batch_source_allocations plant_batch_source_allocations_source_silo_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.plant_batch_source_allocations
    ADD CONSTRAINT plant_batch_source_allocations_source_silo_id_fkey FOREIGN KEY (source_silo_id) REFERENCES public.storage_places(id) ON DELETE RESTRICT;


--
-- Name: plant_batches plant_batches_paddy_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.plant_batches
    ADD CONSTRAINT plant_batches_paddy_batch_id_fkey FOREIGN KEY (paddy_batch_id) REFERENCES public.paddy_batches(id) ON DELETE SET NULL;


--
-- Name: polishing_batch_destinations polishing_batch_destinations_final_rice_silo_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.polishing_batch_destinations
    ADD CONSTRAINT polishing_batch_destinations_final_rice_silo_id_fkey FOREIGN KEY (final_rice_silo_id) REFERENCES public.storage_places(id) ON DELETE CASCADE;


--
-- Name: polishing_batch_destinations polishing_batch_destinations_polishing_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.polishing_batch_destinations
    ADD CONSTRAINT polishing_batch_destinations_polishing_batch_id_fkey FOREIGN KEY (polishing_batch_id) REFERENCES public.polishing_batches(id) ON DELETE CASCADE;


--
-- Name: polishing_batch_polishers polishing_batch_polishers_polisher_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.polishing_batch_polishers
    ADD CONSTRAINT polishing_batch_polishers_polisher_id_fkey FOREIGN KEY (polisher_id) REFERENCES public.storage_places(id) ON DELETE CASCADE;


--
-- Name: polishing_batch_polishers polishing_batch_polishers_polishing_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.polishing_batch_polishers
    ADD CONSTRAINT polishing_batch_polishers_polishing_batch_id_fkey FOREIGN KEY (polishing_batch_id) REFERENCES public.polishing_batches(id) ON DELETE CASCADE;


--
-- Name: polishing_batches polishing_batches_completed_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.polishing_batches
    ADD CONSTRAINT polishing_batches_completed_by_fkey FOREIGN KEY (completed_by) REFERENCES public.profiles(id) ON DELETE SET NULL;


--
-- Name: polishing_batches polishing_batches_rice_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.polishing_batches
    ADD CONSTRAINT polishing_batches_rice_batch_id_fkey FOREIGN KEY (rice_batch_id) REFERENCES public.rice_batches(id) ON DELETE CASCADE;


--
-- Name: polishing_runs polishing_runs_polishing_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.polishing_runs
    ADD CONSTRAINT polishing_runs_polishing_batch_id_fkey FOREIGN KEY (polishing_batch_id) REFERENCES public.polishing_batches(id) ON DELETE CASCADE;


--
-- Name: polishing_runs polishing_runs_production_run_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.polishing_runs
    ADD CONSTRAINT polishing_runs_production_run_id_fkey FOREIGN KEY (production_run_id) REFERENCES public.production_runs(id) ON DELETE CASCADE;


--
-- Name: polishing_runs polishing_runs_rice_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.polishing_runs
    ADD CONSTRAINT polishing_runs_rice_batch_id_fkey FOREIGN KEY (rice_batch_id) REFERENCES public.rice_batches(id);


--
-- Name: polishing_runs polishing_runs_rice_silo_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.polishing_runs
    ADD CONSTRAINT polishing_runs_rice_silo_id_fkey FOREIGN KEY (rice_silo_id) REFERENCES public.storage_places(id) ON DELETE SET NULL;


--
-- Name: process_cycle_history process_cycle_history_cooker_run_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.process_cycle_history
    ADD CONSTRAINT process_cycle_history_cooker_run_id_fkey FOREIGN KEY (cooker_run_id) REFERENCES public.cooker_runs(id) ON DELETE CASCADE;


--
-- Name: process_cycle_history process_cycle_history_dryer_run_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.process_cycle_history
    ADD CONSTRAINT process_cycle_history_dryer_run_id_fkey FOREIGN KEY (dryer_run_id) REFERENCES public.dryer_runs(id) ON DELETE CASCADE;


--
-- Name: process_cycle_history process_cycle_history_physical_place_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.process_cycle_history
    ADD CONSTRAINT process_cycle_history_physical_place_id_fkey FOREIGN KEY (physical_place_id) REFERENCES public.storage_places(id) ON DELETE CASCADE;


--
-- Name: procurements procurements_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.procurements
    ADD CONSTRAINT procurements_batch_id_fkey FOREIGN KEY (batch_id) REFERENCES public.paddy_batches(id) ON DELETE CASCADE;


--
-- Name: procurements procurements_created_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--




--
-- Name: procurements procurements_supplier_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.procurements
    ADD CONSTRAINT procurements_supplier_id_fkey FOREIGN KEY (supplier_id) REFERENCES public.suppliers(id);


--
-- Name: production_runs production_runs_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.production_runs
    ADD CONSTRAINT production_runs_batch_id_fkey FOREIGN KEY (batch_id) REFERENCES public.paddy_batches(id);


--
-- Name: production_runs production_runs_batti_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.production_runs
    ADD CONSTRAINT production_runs_batti_id_fkey FOREIGN KEY (batti_id) REFERENCES public.storage_places(id);


--
-- Name: production_runs production_runs_created_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--




--
-- Name: production_runs production_runs_paddy_issued_for_production_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.production_runs
    ADD CONSTRAINT production_runs_paddy_issued_for_production_id_fkey FOREIGN KEY (paddy_issued_for_production_id) REFERENCES public.paddy_issued_for_production(id);


--
-- Name: production_runs production_runs_paddy_silo_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.production_runs
    ADD CONSTRAINT production_runs_paddy_silo_id_fkey FOREIGN KEY (paddy_silo_id) REFERENCES public.storage_places(id);


--
-- Name: production_runs production_runs_rice_silo_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.production_runs
    ADD CONSTRAINT production_runs_rice_silo_id_fkey FOREIGN KEY (rice_silo_id) REFERENCES public.storage_places(id);


--
-- Name: profiles profiles_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--




--
-- Name: push_subscriptions push_subscriptions_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--




--
-- Name: rice_batches rice_batches_current_silo_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rice_batches
    ADD CONSTRAINT rice_batches_current_silo_id_fkey FOREIGN KEY (current_silo_id) REFERENCES public.storage_places(id) ON DELETE SET NULL;


--
-- Name: rice_batches rice_batches_mill_issued_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rice_batches
    ADD CONSTRAINT rice_batches_mill_issued_id_fkey FOREIGN KEY (mill_issued_id) REFERENCES public.paddy_issued_for_production(id);


--
-- Name: rice_batches rice_batches_rice_silo_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rice_batches
    ADD CONSTRAINT rice_batches_rice_silo_id_fkey FOREIGN KEY (rice_silo_id) REFERENCES public.storage_places(id);


--
-- Name: rice_batches rice_batches_source_mill_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rice_batches
    ADD CONSTRAINT rice_batches_source_mill_batch_id_fkey FOREIGN KEY (source_mill_batch_id) REFERENCES public.paddy_issued_for_production(id) ON DELETE SET NULL;


--
-- Name: rice_batches rice_batches_source_production_run_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rice_batches
    ADD CONSTRAINT rice_batches_source_production_run_id_fkey FOREIGN KEY (source_production_run_id) REFERENCES public.production_runs(id) ON DELETE SET NULL;


--
-- Name: rice_batches rice_batches_source_rice_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rice_batches
    ADD CONSTRAINT rice_batches_source_rice_batch_id_fkey FOREIGN KEY (source_rice_batch_id) REFERENCES public.rice_batches(id) ON DELETE SET NULL;


--
-- Name: rice_sales rice_sales_party_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rice_sales
    ADD CONSTRAINT rice_sales_party_id_fkey FOREIGN KEY (party_id) REFERENCES public.parties(id) ON DELETE SET NULL;


--
-- Name: rice_sales rice_sales_production_run_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rice_sales
    ADD CONSTRAINT rice_sales_production_run_id_fkey FOREIGN KEY (production_run_id) REFERENCES public.production_runs(id) ON DELETE CASCADE;


--
-- Name: sales sales_agency_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sales
    ADD CONSTRAINT sales_agency_id_fkey FOREIGN KEY (agency_id) REFERENCES public.govt_agencies(id);


--
-- Name: sales sales_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sales
    ADD CONSTRAINT sales_batch_id_fkey FOREIGN KEY (batch_id) REFERENCES public.paddy_batches(id) ON DELETE SET NULL;


--
-- Name: sales sales_created_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--




--
-- Name: sales sales_customer_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sales
    ADD CONSTRAINT sales_customer_id_fkey FOREIGN KEY (customer_id) REFERENCES public.customers(id);


--
-- Name: sales sales_party_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sales
    ADD CONSTRAINT sales_party_id_fkey FOREIGN KEY (party_id) REFERENCES public.parties(id) ON DELETE SET NULL;


--
-- Name: storage_activity_events storage_activity_events_destination_place_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.storage_activity_events
    ADD CONSTRAINT storage_activity_events_destination_place_id_fkey FOREIGN KEY (destination_place_id) REFERENCES public.storage_places(id) ON DELETE SET NULL;


--
-- Name: storage_activity_events storage_activity_events_physical_place_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.storage_activity_events
    ADD CONSTRAINT storage_activity_events_physical_place_id_fkey FOREIGN KEY (physical_place_id) REFERENCES public.storage_places(id) ON DELETE RESTRICT;


--
-- Name: storage_activity_events storage_activity_events_plant_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.storage_activity_events
    ADD CONSTRAINT storage_activity_events_plant_batch_id_fkey FOREIGN KEY (plant_batch_id) REFERENCES public.plant_batches(id) ON DELETE SET NULL;


--
-- Name: storage_activity_events storage_activity_events_source_place_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.storage_activity_events
    ADD CONSTRAINT storage_activity_events_source_place_id_fkey FOREIGN KEY (source_place_id) REFERENCES public.storage_places(id) ON DELETE SET NULL;


--
-- Name: storage_location_locks storage_location_locks_storage_place_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.storage_location_locks
    ADD CONSTRAINT storage_location_locks_storage_place_id_fkey FOREIGN KEY (storage_place_id) REFERENCES public.storage_places(id) ON DELETE CASCADE;


--
-- Name: supplier_payments supplier_payments_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.supplier_payments
    ADD CONSTRAINT supplier_payments_batch_id_fkey FOREIGN KEY (batch_id) REFERENCES public.paddy_batches(id) ON DELETE SET NULL;


--
-- Name: supplier_payments supplier_payments_created_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--




--
-- Name: supplier_payments supplier_payments_supplier_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.supplier_payments
    ADD CONSTRAINT supplier_payments_supplier_id_fkey FOREIGN KEY (supplier_id) REFERENCES public.suppliers(id);


--
-- Name: transaction_audit_log transaction_audit_log_actor_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--




--
-- Name: user_roles user_roles_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--




--
-- Name: user_tab_permissions user_tab_permissions_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_tab_permissions
    ADD CONSTRAINT user_tab_permissions_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.profiles(id) ON DELETE CASCADE;


--
-- Name: rice_batches Allow authenticated delete on rice_batches; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Allow authenticated delete on rice_batches" ON public.rice_batches FOR DELETE TO authenticated USING (true);


--
-- Name: rice_batches Allow authenticated insert on rice_batches; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Allow authenticated insert on rice_batches" ON public.rice_batches FOR INSERT TO authenticated WITH CHECK (true);


--
-- Name: rice_batches Allow authenticated select on rice_batches; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Allow authenticated select on rice_batches" ON public.rice_batches FOR SELECT TO authenticated USING (true);


--
-- Name: rice_batches Allow authenticated update on rice_batches; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Allow authenticated update on rice_batches" ON public.rice_batches FOR UPDATE TO authenticated USING (true) WITH CHECK (true);


--
-- Name: godown_lot_inventory Allow authenticated users to manage godown lot inventory; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Allow authenticated users to manage godown lot inventory" ON public.godown_lot_inventory TO authenticated USING (true);


--
-- Name: godown_lot_inventory Allow authenticated users to view godown lot inventory; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Allow authenticated users to view godown lot inventory" ON public.godown_lot_inventory FOR SELECT TO authenticated USING (true);


--
-- Name: push_subscriptions Users can manage their push subscriptions; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Users can manage their push subscriptions" ON public.push_subscriptions TO authenticated USING ((user_id = auth.uid())) WITH CHECK ((user_id = auth.uid()));


--
-- Name: active_unload_batches; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.active_unload_batches ENABLE ROW LEVEL SECURITY;

--
-- Name: active_unload_batches active_unload_batches_auth_read; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY active_unload_batches_auth_read ON public.active_unload_batches FOR SELECT TO authenticated USING (true);


--
-- Name: active_unload_batches active_unload_batches_auth_write; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY active_unload_batches_auth_write ON public.active_unload_batches TO authenticated USING (true) WITH CHECK (true);


--
-- Name: active_unload_destinations; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.active_unload_destinations ENABLE ROW LEVEL SECURITY;

--
-- Name: active_unload_destinations active_unload_destinations_auth_read; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY active_unload_destinations_auth_read ON public.active_unload_destinations FOR SELECT TO authenticated USING (true);


--
-- Name: active_unload_destinations active_unload_destinations_auth_write; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY active_unload_destinations_auth_write ON public.active_unload_destinations TO authenticated USING (true) WITH CHECK (true);


--
-- Name: analysis_records; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.analysis_records ENABLE ROW LEVEL SECURITY;

--
-- Name: analysis_records analysis_records_delete_auth; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY analysis_records_delete_auth ON public.analysis_records FOR DELETE TO authenticated USING (((created_by = auth.uid()) OR (auth.uid() IS NULL)));


--
-- Name: analysis_records analysis_records_insert_auth; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY analysis_records_insert_auth ON public.analysis_records FOR INSERT TO authenticated WITH CHECK (true);


--
-- Name: analysis_records analysis_records_select_auth; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY analysis_records_select_auth ON public.analysis_records FOR SELECT TO authenticated USING (true);


--
-- Name: analysis_records analysis_records_update_auth; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY analysis_records_update_auth ON public.analysis_records FOR UPDATE TO authenticated USING (true) WITH CHECK (true);


--
-- Name: transaction_audit_log audit_log_select_policy; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY audit_log_select_policy ON public.transaction_audit_log FOR SELECT USING (true);


--
-- Name: batch_audit_log; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.batch_audit_log ENABLE ROW LEVEL SECURITY;

--
-- Name: batch_audit_log batch_audit_log_read_all; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY batch_audit_log_read_all ON public.batch_audit_log FOR SELECT TO authenticated USING (true);


--
-- Name: batch_audit_log batch_audit_log_write_all; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY batch_audit_log_write_all ON public.batch_audit_log TO authenticated USING (true) WITH CHECK (true);


--
-- Name: collections; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.collections ENABLE ROW LEVEL SECURITY;

--
-- Name: collections collections_read_all; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY collections_read_all ON public.collections FOR SELECT TO authenticated USING (true);


--
-- Name: collections collections_write_all; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY collections_write_all ON public.collections TO authenticated USING (true) WITH CHECK (true);


--
-- Name: cooked_plant_batches cooked_batches_auth_read; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY cooked_batches_auth_read ON public.cooked_plant_batches FOR SELECT TO authenticated USING (true);


--
-- Name: cooked_plant_batch_sources; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.cooked_plant_batch_sources ENABLE ROW LEVEL SECURITY;

--
-- Name: cooked_plant_batch_sources cooked_plant_batch_sources_auth_read; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY cooked_plant_batch_sources_auth_read ON public.cooked_plant_batch_sources FOR SELECT TO authenticated USING (true);


--
-- Name: cooked_plant_batches; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.cooked_plant_batches ENABLE ROW LEVEL SECURITY;

--
-- Name: cooker_analysis_records cooker_analysis_auth_insert; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY cooker_analysis_auth_insert ON public.cooker_analysis_records FOR INSERT TO authenticated WITH CHECK (true);


--
-- Name: cooker_analysis_records cooker_analysis_auth_read; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY cooker_analysis_auth_read ON public.cooker_analysis_records FOR SELECT TO authenticated USING (true);


--
-- Name: cooker_analysis_records; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.cooker_analysis_records ENABLE ROW LEVEL SECURITY;

--
-- Name: cooker_holding_entries; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.cooker_holding_entries ENABLE ROW LEVEL SECURITY;

--
-- Name: cooker_holding_entries cooker_holding_entries_auth_all; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY cooker_holding_entries_auth_all ON public.cooker_holding_entries TO authenticated USING (true) WITH CHECK (true);


--
-- Name: cooker_operation_destinations; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.cooker_operation_destinations ENABLE ROW LEVEL SECURITY;

--
-- Name: cooker_operation_destinations cooker_operation_destinations_auth_read; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY cooker_operation_destinations_auth_read ON public.cooker_operation_destinations FOR SELECT TO authenticated USING (true);


--
-- Name: cooker_operation_sources; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.cooker_operation_sources ENABLE ROW LEVEL SECURITY;

--
-- Name: cooker_operation_sources cooker_operation_sources_auth_read; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY cooker_operation_sources_auth_read ON public.cooker_operation_sources FOR SELECT TO authenticated USING (true);


--
-- Name: cooker_operations; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.cooker_operations ENABLE ROW LEVEL SECURITY;

--
-- Name: cooker_operations cooker_operations_auth_read; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY cooker_operations_auth_read ON public.cooker_operations FOR SELECT TO authenticated USING (true);


--
-- Name: cooker_plant_batches; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.cooker_plant_batches ENABLE ROW LEVEL SECURITY;

--
-- Name: cooker_plant_batches cooker_plant_batches_auth_read; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY cooker_plant_batches_auth_read ON public.cooker_plant_batches FOR SELECT TO authenticated USING (true);


--
-- Name: cooker_runs; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.cooker_runs ENABLE ROW LEVEL SECURITY;

--
-- Name: cooker_runs cooker_runs_auth_read; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY cooker_runs_auth_read ON public.cooker_runs FOR SELECT TO authenticated USING (true);


--
-- Name: cooker_unload_batches; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.cooker_unload_batches ENABLE ROW LEVEL SECURITY;

--
-- Name: cooker_unload_batches cooker_unload_batches_auth_read; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY cooker_unload_batches_auth_read ON public.cooker_unload_batches FOR SELECT TO authenticated USING (true);


--
-- Name: cooker_unload_destinations; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.cooker_unload_destinations ENABLE ROW LEVEL SECURITY;

--
-- Name: cooker_unload_destinations cooker_unload_destinations_auth_read; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY cooker_unload_destinations_auth_read ON public.cooker_unload_destinations FOR SELECT TO authenticated USING (true);


--
-- Name: customers; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.customers ENABLE ROW LEVEL SECURITY;

--
-- Name: customers customers_read_all; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY customers_read_all ON public.customers FOR SELECT TO authenticated USING (true);


--
-- Name: customers customers_write_all; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY customers_write_all ON public.customers TO authenticated USING (true) WITH CHECK (true);


--
-- Name: dried_plant_batch_sources; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.dried_plant_batch_sources ENABLE ROW LEVEL SECURITY;

--
-- Name: dried_plant_batch_sources dried_plant_batch_sources_auth_read; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY dried_plant_batch_sources_auth_read ON public.dried_plant_batch_sources FOR SELECT TO authenticated USING (true);


--
-- Name: dried_plant_batch_sources dried_plant_batch_sources_auth_write; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY dried_plant_batch_sources_auth_write ON public.dried_plant_batch_sources TO authenticated USING (true) WITH CHECK (true);


--
-- Name: dried_plant_batches; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.dried_plant_batches ENABLE ROW LEVEL SECURITY;

--
-- Name: dried_plant_batches dried_plant_batches_auth_read; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY dried_plant_batches_auth_read ON public.dried_plant_batches FOR SELECT TO authenticated USING (true);


--
-- Name: dried_plant_batches dried_plant_batches_auth_write; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY dried_plant_batches_auth_write ON public.dried_plant_batches TO authenticated USING (true) WITH CHECK (true);


--
-- Name: dryer_holding_entries; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.dryer_holding_entries ENABLE ROW LEVEL SECURITY;

--
-- Name: dryer_holding_entries dryer_holding_entries_auth_all; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY dryer_holding_entries_auth_all ON public.dryer_holding_entries TO authenticated USING (true) WITH CHECK (true);


--
-- Name: dryer_runs; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.dryer_runs ENABLE ROW LEVEL SECURITY;

--
-- Name: dryer_runs dryer_runs_auth_read; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY dryer_runs_auth_read ON public.dryer_runs FOR SELECT TO authenticated USING (true);


--
-- Name: dryer_runs dryer_runs_auth_write; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY dryer_runs_auth_write ON public.dryer_runs TO authenticated USING (true) WITH CHECK (true);


--
-- Name: drying_events; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.drying_events ENABLE ROW LEVEL SECURITY;

--
-- Name: drying_events drying_events_auth_read; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY drying_events_auth_read ON public.drying_events FOR SELECT TO authenticated USING (true);


--
-- Name: drying_events drying_events_auth_write; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY drying_events_auth_write ON public.drying_events TO authenticated USING (true) WITH CHECK (true);


--
-- Name: expenses; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.expenses ENABLE ROW LEVEL SECURITY;

--
-- Name: expenses expenses_read_all; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY expenses_read_all ON public.expenses FOR SELECT TO authenticated USING (true);


--
-- Name: expenses expenses_write_all; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY expenses_write_all ON public.expenses TO authenticated USING (true) WITH CHECK (true);


--
-- Name: godown_lot_inventory; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.godown_lot_inventory ENABLE ROW LEVEL SECURITY;

--
-- Name: govt_agencies; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.govt_agencies ENABLE ROW LEVEL SECURITY;

--
-- Name: govt_agencies govt_agencies_read_all; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY govt_agencies_read_all ON public.govt_agencies FOR SELECT TO authenticated USING (true);


--
-- Name: govt_agencies govt_agencies_write_all; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY govt_agencies_write_all ON public.govt_agencies TO authenticated USING (true) WITH CHECK (true);


--
-- Name: govt_obligations; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.govt_obligations ENABLE ROW LEVEL SECURITY;

--
-- Name: govt_obligations govt_obligations_read_all; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY govt_obligations_read_all ON public.govt_obligations FOR SELECT TO authenticated USING (true);


--
-- Name: govt_obligations govt_obligations_write_all; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY govt_obligations_write_all ON public.govt_obligations TO authenticated USING (true) WITH CHECK (true);


--
-- Name: input_batch_timeline; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.input_batch_timeline ENABLE ROW LEVEL SECURITY;

--
-- Name: interest_calculations; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.interest_calculations ENABLE ROW LEVEL SECURITY;

--
-- Name: interest_calculations interest_calculations_auth_all; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY interest_calculations_auth_all ON public.interest_calculations TO authenticated USING (true) WITH CHECK (true);


--
-- Name: inventory; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.inventory ENABLE ROW LEVEL SECURITY;

--
-- Name: inventory inventory_read_all; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY inventory_read_all ON public.inventory FOR SELECT TO authenticated USING (true);


--
-- Name: inventory inventory_write_all; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY inventory_write_all ON public.inventory TO authenticated USING (true) WITH CHECK (true);


--
-- Name: paddy_issued_for_production issued_paddy_create; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY issued_paddy_create ON public.paddy_issued_for_production FOR INSERT WITH CHECK (true);


--
-- Name: paddy_issued_for_production issued_paddy_delete; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY issued_paddy_delete ON public.paddy_issued_for_production FOR DELETE USING (true);


--
-- Name: paddy_issued_for_production issued_paddy_read; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY issued_paddy_read ON public.paddy_issued_for_production FOR SELECT USING (true);


--
-- Name: paddy_issued_for_production issued_paddy_update; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY issued_paddy_update ON public.paddy_issued_for_production FOR UPDATE USING (true) WITH CHECK (true);


--
-- Name: loans; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.loans ENABLE ROW LEVEL SECURITY;

--
-- Name: mill_analysis_records mill_analysis_auth_read; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY mill_analysis_auth_read ON public.mill_analysis_records FOR SELECT TO authenticated USING (true);


--
-- Name: mill_analysis_records; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.mill_analysis_records ENABLE ROW LEVEL SECURITY;

--
-- Name: mill_settings; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.mill_settings ENABLE ROW LEVEL SECURITY;

--
-- Name: mill_transfers; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.mill_transfers ENABLE ROW LEVEL SECURITY;

--
-- Name: mill_transfers mill_transfers_auth_read; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY mill_transfers_auth_read ON public.mill_transfers FOR SELECT TO authenticated USING (true);


--
-- Name: mill_settings ms_read_all; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY ms_read_all ON public.mill_settings FOR SELECT TO authenticated USING (true);


--
-- Name: mill_settings ms_write_owner; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY ms_write_owner ON public.mill_settings FOR UPDATE TO authenticated USING (public.is_owner(auth.uid())) WITH CHECK (public.is_owner(auth.uid()));


--
-- Name: profiles p_ins; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY p_ins ON public.profiles FOR INSERT TO authenticated WITH CHECK ((auth.uid() = id));


--
-- Name: profiles p_ins_service; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY p_ins_service ON public.profiles FOR INSERT TO service_role WITH CHECK (true);


--
-- Name: profiles p_sel; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY p_sel ON public.profiles FOR SELECT TO authenticated USING (true);


--
-- Name: profiles p_upd; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY p_upd ON public.profiles FOR UPDATE TO authenticated USING ((auth.uid() = id));


--
-- Name: paddy_batches; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.paddy_batches ENABLE ROW LEVEL SECURITY;

--
-- Name: paddy_batches paddy_batches_read_all; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY paddy_batches_read_all ON public.paddy_batches FOR SELECT TO authenticated USING (true);


--
-- Name: paddy_batches paddy_batches_write_all; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY paddy_batches_write_all ON public.paddy_batches TO authenticated USING (true) WITH CHECK (true);


--
-- Name: paddy_intakes; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.paddy_intakes ENABLE ROW LEVEL SECURITY;

--
-- Name: paddy_intakes paddy_intakes_read_all; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY paddy_intakes_read_all ON public.paddy_intakes FOR SELECT TO authenticated USING (true);


--
-- Name: paddy_intakes paddy_intakes_write_all; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY paddy_intakes_write_all ON public.paddy_intakes TO authenticated USING (true) WITH CHECK (true);


--
-- Name: paddy_issued_for_production; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.paddy_issued_for_production ENABLE ROW LEVEL SECURITY;

--
-- Name: paddy_production_issues; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.paddy_production_issues ENABLE ROW LEVEL SECURITY;

--
-- Name: parties; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.parties ENABLE ROW LEVEL SECURITY;

--
-- Name: pending_issue_activity_states pending_issue_activity_authenticated_access; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY pending_issue_activity_authenticated_access ON public.pending_issue_activity_states USING (true) WITH CHECK (true);


--
-- Name: pending_issue_activity_states; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.pending_issue_activity_states ENABLE ROW LEVEL SECURITY;

--
-- Name: plant_batch_source_allocations; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.plant_batch_source_allocations ENABLE ROW LEVEL SECURITY;

--
-- Name: plant_batch_source_allocations plant_batch_source_allocations_auth_all; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY plant_batch_source_allocations_auth_all ON public.plant_batch_source_allocations TO authenticated USING (true) WITH CHECK (true);


--
-- Name: plant_batches; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.plant_batches ENABLE ROW LEVEL SECURITY;

--
-- Name: plant_batches plant_batches_delete_auth; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY plant_batches_delete_auth ON public.plant_batches FOR DELETE TO authenticated USING (true);


--
-- Name: plant_batches plant_batches_insert_auth; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY plant_batches_insert_auth ON public.plant_batches FOR INSERT TO authenticated WITH CHECK (true);


--
-- Name: plant_batches plant_batches_select_auth; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY plant_batches_select_auth ON public.plant_batches FOR SELECT TO authenticated USING (true);


--
-- Name: plant_batches plant_batches_update_auth; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY plant_batches_update_auth ON public.plant_batches FOR UPDATE TO authenticated USING (true) WITH CHECK (true);


--
-- Name: polishing_batch_destinations; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.polishing_batch_destinations ENABLE ROW LEVEL SECURITY;

--
-- Name: polishing_batch_destinations polishing_batch_destinations_read_all; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY polishing_batch_destinations_read_all ON public.polishing_batch_destinations FOR SELECT USING (true);


--
-- Name: polishing_batch_destinations polishing_batch_destinations_write_all; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY polishing_batch_destinations_write_all ON public.polishing_batch_destinations USING (true) WITH CHECK (true);


--
-- Name: polishing_batch_polishers; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.polishing_batch_polishers ENABLE ROW LEVEL SECURITY;

--
-- Name: polishing_batch_polishers polishing_batch_polishers_read_all; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY polishing_batch_polishers_read_all ON public.polishing_batch_polishers FOR SELECT USING (true);


--
-- Name: polishing_batch_polishers polishing_batch_polishers_write_all; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY polishing_batch_polishers_write_all ON public.polishing_batch_polishers USING (true) WITH CHECK (true);


--
-- Name: polishing_batches; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.polishing_batches ENABLE ROW LEVEL SECURITY;

--
-- Name: polishing_batches polishing_batches_read_all; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY polishing_batches_read_all ON public.polishing_batches FOR SELECT USING (true);


--
-- Name: polishing_batches polishing_batches_write_all; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY polishing_batches_write_all ON public.polishing_batches USING (true) WITH CHECK (true);


--
-- Name: polishing_runs; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.polishing_runs ENABLE ROW LEVEL SECURITY;

--
-- Name: polishing_runs polishing_runs_read_all; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY polishing_runs_read_all ON public.polishing_runs FOR SELECT USING (true);


--
-- Name: polishing_runs polishing_runs_write_all; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY polishing_runs_write_all ON public.polishing_runs USING (true) WITH CHECK (true);


--
-- Name: paddy_production_issues ppi_read_write; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY ppi_read_write ON public.paddy_production_issues TO authenticated USING (true) WITH CHECK (true);


--
-- Name: process_cycle_history; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.process_cycle_history ENABLE ROW LEVEL SECURITY;

--
-- Name: process_cycle_history process_cycle_history_auth_read; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY process_cycle_history_auth_read ON public.process_cycle_history FOR SELECT TO authenticated USING (true);


--
-- Name: procurements; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.procurements ENABLE ROW LEVEL SECURITY;

--
-- Name: procurements procurements_read_all; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY procurements_read_all ON public.procurements FOR SELECT TO authenticated USING (true);


--
-- Name: procurements procurements_write_all; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY procurements_write_all ON public.procurements TO authenticated USING (true) WITH CHECK (true);


--
-- Name: production_runs; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.production_runs ENABLE ROW LEVEL SECURITY;

--
-- Name: production_runs production_runs_read_all; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY production_runs_read_all ON public.production_runs FOR SELECT TO authenticated USING (true);


--
-- Name: production_runs production_runs_write_all; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY production_runs_write_all ON public.production_runs TO authenticated USING (true) WITH CHECK (true);


--
-- Name: profiles; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;

--
-- Name: push_alarm_deliveries; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.push_alarm_deliveries ENABLE ROW LEVEL SECURITY;

--
-- Name: push_subscriptions; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.push_subscriptions ENABLE ROW LEVEL SECURITY;

--
-- Name: rice_batches; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.rice_batches ENABLE ROW LEVEL SECURITY;

--
-- Name: rice_sales; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.rice_sales ENABLE ROW LEVEL SECURITY;

--
-- Name: rice_sales rice_sales_read_all; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY rice_sales_read_all ON public.rice_sales FOR SELECT USING (true);


--
-- Name: rice_sales rice_sales_write_all; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY rice_sales_write_all ON public.rice_sales USING (true) WITH CHECK (true);


--
-- Name: sales; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.sales ENABLE ROW LEVEL SECURITY;

--
-- Name: sales sales_read_all; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY sales_read_all ON public.sales FOR SELECT TO authenticated USING (true);


--
-- Name: sales sales_write_all; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY sales_write_all ON public.sales TO authenticated USING (true) WITH CHECK (true);


--
-- Name: storage_activity_events; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.storage_activity_events ENABLE ROW LEVEL SECURITY;

--
-- Name: storage_activity_events storage_activity_events_auth_read; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY storage_activity_events_auth_read ON public.storage_activity_events FOR SELECT TO authenticated USING (true);


--
-- Name: storage_location_locks; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.storage_location_locks ENABLE ROW LEVEL SECURITY;

--
-- Name: storage_location_locks storage_location_locks_auth_read; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY storage_location_locks_auth_read ON public.storage_location_locks FOR SELECT TO authenticated USING (true);


--
-- Name: storage_places; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.storage_places ENABLE ROW LEVEL SECURITY;

--
-- Name: storage_places storage_places_read_all; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY storage_places_read_all ON public.storage_places FOR SELECT TO authenticated USING (true);


--
-- Name: storage_places storage_places_write_all; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY storage_places_write_all ON public.storage_places TO authenticated USING (true) WITH CHECK (true);


--
-- Name: supplier_payments; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.supplier_payments ENABLE ROW LEVEL SECURITY;

--
-- Name: supplier_payments supplier_payments_read_all; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY supplier_payments_read_all ON public.supplier_payments FOR SELECT TO authenticated USING (true);


--
-- Name: supplier_payments supplier_payments_write_all; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY supplier_payments_write_all ON public.supplier_payments TO authenticated USING (true) WITH CHECK (true);


--
-- Name: suppliers; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.suppliers ENABLE ROW LEVEL SECURITY;

--
-- Name: suppliers suppliers_read_all; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY suppliers_read_all ON public.suppliers FOR SELECT TO authenticated USING (true);


--
-- Name: suppliers suppliers_write_all; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY suppliers_write_all ON public.suppliers TO authenticated USING (true) WITH CHECK (true);


--
-- Name: transaction_audit_log; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.transaction_audit_log ENABLE ROW LEVEL SECURITY;

--
-- Name: user_roles ur_ins_service; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY ur_ins_service ON public.user_roles FOR INSERT TO service_role WITH CHECK (true);


--
-- Name: user_roles ur_mgr; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY ur_mgr ON public.user_roles TO authenticated USING (public.is_owner(auth.uid())) WITH CHECK (public.is_owner(auth.uid()));


--
-- Name: user_roles ur_sel; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY ur_sel ON public.user_roles FOR SELECT TO authenticated USING (true);


--
-- Name: user_roles; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.user_roles ENABLE ROW LEVEL SECURITY;

--
-- Name: user_tab_permissions; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.user_tab_permissions ENABLE ROW LEVEL SECURITY;

--
-- Name: user_tab_permissions user_tab_permissions_read_own_or_owner; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY user_tab_permissions_read_own_or_owner ON public.user_tab_permissions FOR SELECT TO authenticated USING (((user_id = auth.uid()) OR public.is_owner(auth.uid())));


--
-- PostgreSQL database dump complete
--




-- ===== 02_access_and_seed.sql =====
-- Access rules, starting rows and platform hooks for the imported Mill Operations database.

-- 1. Starting rows the app expects to exist.
INSERT INTO public.inventory (product, quantity_qtl, updated_at) VALUES ('paddy', 0.000, now()) ON CONFLICT DO NOTHING;
INSERT INTO public.inventory (product, quantity_qtl, updated_at) VALUES ('rice', 0.000, now()) ON CONFLICT DO NOTHING;
INSERT INTO public.inventory (product, quantity_qtl, updated_at) VALUES ('bran', 0.000, now()) ON CONFLICT DO NOTHING;
INSERT INTO public.inventory (product, quantity_qtl, updated_at) VALUES ('broken_rice', 0.000, now()) ON CONFLICT DO NOTHING;
INSERT INTO public.inventory (product, quantity_qtl, updated_at) VALUES ('husk', 0.000, now()) ON CONFLICT DO NOTHING;
INSERT INTO public.mill_settings (id, opening_balances_set, opening_cash, opening_bank, set_at, updated_at) VALUES (1, false, 0.00, 0.00, NULL, now()) ON CONFLICT DO NOTHING;

-- 2. Tables that had no row-level protection at all.
ALTER TABLE public.holdings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.holding_movements ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.godown_lots ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.dryer_source_allocations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.paddy_issued_for_production_delete_actions ENABLE ROW LEVEL SECURITY;
CREATE POLICY holdings_auth_all ON public.holdings FOR ALL TO authenticated USING (true) WITH CHECK (true);
CREATE POLICY holding_movements_auth_all ON public.holding_movements FOR ALL TO authenticated USING (true) WITH CHECK (true);
CREATE POLICY godown_lots_auth_all ON public.godown_lots FOR ALL TO authenticated USING (true) WITH CHECK (true);
CREATE POLICY dryer_source_allocations_auth_all ON public.dryer_source_allocations FOR ALL TO authenticated USING (true) WITH CHECK (true);
CREATE POLICY paddy_issue_delete_actions_auth_all ON public.paddy_issued_for_production_delete_actions FOR ALL TO authenticated USING (true) WITH CHECK (true);

-- 3. Tables that were protected but had no rule letting signed-in staff use them.
CREATE POLICY parties_auth_all ON public.parties FOR ALL TO authenticated USING (true) WITH CHECK (true);
CREATE POLICY loans_auth_all ON public.loans FOR ALL TO authenticated USING (true) WITH CHECK (true);
CREATE POLICY input_batch_timeline_auth_all ON public.input_batch_timeline FOR ALL TO authenticated USING (true) WITH CHECK (true);

-- 4. Rules that were open to visitors who are not signed in: signed-in staff only.
ALTER POLICY issued_paddy_create ON public.paddy_issued_for_production TO authenticated;
ALTER POLICY issued_paddy_delete ON public.paddy_issued_for_production TO authenticated;
ALTER POLICY issued_paddy_read ON public.paddy_issued_for_production TO authenticated;
ALTER POLICY issued_paddy_update ON public.paddy_issued_for_production TO authenticated;
ALTER POLICY pending_issue_activity_authenticated_access ON public.pending_issue_activity_states TO authenticated;
ALTER POLICY polishing_batch_destinations_read_all ON public.polishing_batch_destinations TO authenticated;
ALTER POLICY polishing_batch_destinations_write_all ON public.polishing_batch_destinations TO authenticated;
ALTER POLICY polishing_batch_polishers_read_all ON public.polishing_batch_polishers TO authenticated;
ALTER POLICY polishing_batch_polishers_write_all ON public.polishing_batch_polishers TO authenticated;
ALTER POLICY polishing_batches_read_all ON public.polishing_batches TO authenticated;
ALTER POLICY polishing_batches_write_all ON public.polishing_batches TO authenticated;
ALTER POLICY polishing_runs_read_all ON public.polishing_runs TO authenticated;
ALTER POLICY polishing_runs_write_all ON public.polishing_runs TO authenticated;
ALTER POLICY rice_sales_read_all ON public.rice_sales TO authenticated;
ALTER POLICY rice_sales_write_all ON public.rice_sales TO authenticated;
ALTER POLICY audit_log_select_policy ON public.transaction_audit_log TO authenticated;

-- 5. Views must apply the caller's access rules.
ALTER VIEW public.cash_movements SET (security_invoker = on);
ALTER VIEW public.dryer_transfer_events SET (security_invoker = on);

-- 6. New accounts never pick their own role: only the very first account becomes
--    the owner; every other role is granted by the owner from the Users page.
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE uc INT; uname TEXT;
BEGIN
  uname := NEW.raw_user_meta_data->>'username';
  INSERT INTO public.profiles (id, username, full_name, email)
    VALUES (NEW.id, uname, NEW.raw_user_meta_data->>'full_name', NEW.email)
    ON CONFLICT DO NOTHING;
  SELECT COUNT(*) INTO uc FROM public.profiles;
  IF uc = 1 THEN
    INSERT INTO public.user_roles (user_id, role) VALUES (NEW.id, 'owner') ON CONFLICT DO NOTHING;
  END IF;
  RETURN NEW;
END; $$;



-- 7. Who may reach the data at all: signed-in staff and the server, never anonymous visitors.
REVOKE ALL ON ALL TABLES IN SCHEMA public FROM anon, PUBLIC;
REVOKE ALL ON ALL SEQUENCES IN SCHEMA public FROM anon, PUBLIC;
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA public FROM anon, PUBLIC;
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO authenticated;
GRANT ALL ON ALL TABLES IN SCHEMA public TO service_role;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO authenticated, service_role;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA public TO authenticated, service_role;
-- Server-only tables.
REVOKE ALL ON public.push_alarm_deliveries FROM authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.transaction_audit_log FROM authenticated;

-- 8. Photo and payment-proof files: signed-in staff only.
DROP POLICY IF EXISTS godown_photos_auth_read ON storage.objects;
DROP POLICY IF EXISTS godown_photos_auth_insert ON storage.objects;
DROP POLICY IF EXISTS godown_photos_auth_update ON storage.objects;
DROP POLICY IF EXISTS godown_photos_auth_delete ON storage.objects;
CREATE POLICY godown_photos_auth_read ON storage.objects FOR SELECT TO authenticated USING (bucket_id = 'godown-photos');
CREATE POLICY godown_photos_auth_insert ON storage.objects FOR INSERT TO authenticated WITH CHECK (bucket_id = 'godown-photos');
CREATE POLICY godown_photos_auth_update ON storage.objects FOR UPDATE TO authenticated USING (bucket_id = 'godown-photos');
CREATE POLICY godown_photos_auth_delete ON storage.objects FOR DELETE TO authenticated USING (bucket_id = 'godown-photos');
CREATE POLICY payment_proofs_auth_read ON storage.objects FOR SELECT TO authenticated USING (bucket_id = 'payment-proofs');
CREATE POLICY payment_proofs_auth_insert ON storage.objects FOR INSERT TO authenticated WITH CHECK (bucket_id = 'payment-proofs');
CREATE POLICY payment_proofs_auth_update ON storage.objects FOR UPDATE TO authenticated USING (bucket_id = 'payment-proofs');

-- 9. Live updates of silo, dryer and cooker status.
ALTER PUBLICATION supabase_realtime ADD TABLE public.storage_places;


-- ===== 03_hardening.sql =====
-- Hardening and speed-ups for the imported Mill Operations database.

-- 1. Functions run with a fixed lookup path.
ALTER FUNCTION public.complete_silo_loading(silo_id uuid) SET search_path = public;
ALTER FUNCTION public.consume_from_holdings(loc_id uuid, req_qty numeric, dest_id uuid, op_id uuid, op_name text) SET search_path = public;
ALTER FUNCTION public.generate_polish_batch_number() SET search_path = public;
ALTER FUNCTION public.get_batch_remaining(batch_id uuid) SET search_path = public;
ALTER FUNCTION public.get_next_input_batch_name() SET search_path = public;
ALTER FUNCTION public.record_batch_analysis(p_drying_session_id text, p_stage text, p_broken numeric, p_rice numeric, p_discolour_grain numeric, p_moisture numeric) SET search_path = public;
ALTER FUNCTION public.record_silo_loading_start(silo_id uuid, issue_id uuid, qty_qtl numeric, batti_id uuid, process_text text, variety_text text) SET search_path = public;
ALTER FUNCTION public.set_storage_place_lifecycle_timestamps() SET search_path = public;
ALTER FUNCTION public.touch_updated_at() SET search_path = public;
ALTER FUNCTION public.tr_log_production_run_added() SET search_path = public;

-- 2. Trigger functions run automatically on data changes and are never called directly.
REVOKE EXECUTE ON FUNCTION public.batch_add_inv() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.batch_update_inv() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.coll_apply() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.copy_cooker_batch_source_lineage() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.create_cooker_plant_batch_for_operation() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.create_govt_obligation_for_batch() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.guard_cooker_destination_metadata() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.guard_direct_dryer_unload_locations() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.guard_intake_storage_locations() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.handle_new_user() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.link_cooked_batch_to_cooker_plant_batch() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.link_dryer_unload_event_to_dried_batch() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.lock_active_unload_destination() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.lock_cooker_operation_source() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.lock_cooker_unload_destination() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.persist_dryer_direct_sources() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.prepare_cooker_operation_lineage() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.prepare_cooker_source_allocation() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.prepare_dryer_source_allocation() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.proc_outstanding() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.prod_apply() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.prod_update_apply() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.record_cooker_process_cycle() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.record_dryer_process_cycle() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.record_intake_process_activity() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.record_issue_to_production_activity_event() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.sales_apply() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.set_dryer_run_plant_batch_id() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.set_plant_batch_id() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.set_storage_place_lifecycle_timestamps() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.sp_apply() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.sync_active_unload_storage_lock() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.sync_completed_dryer_unload_metadata() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.sync_cooker_allocation_lineage() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.sync_cooker_issue_destination_activity() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.sync_cooker_issue_source_activity() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.sync_cooker_operation_plant_batch() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.sync_cooker_operation_storage_lock() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.sync_cooker_plant_batch_quantities() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.sync_cooker_plant_batch_status() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.sync_cooker_source_plant_batch() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.sync_cooker_unload_storage_lock() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.sync_dryer_allocation_lineage() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.sync_dryer_unload_silo_metadata() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.sync_drying_event_storage_lock() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.sync_process_cycle_history_end() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.touch_updated_at() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.tr_audit_batch() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.tr_audit_collection() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.tr_audit_expense() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.tr_audit_intake() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.tr_audit_loan() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.tr_audit_party() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.tr_audit_proc() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.tr_audit_prod() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.tr_audit_prod_update() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.tr_audit_sale() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.tr_log_production_run_added() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.trg_reconcile_dryer_after_dried_batch_change() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.update_dried_batch_remaining_quantity() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.update_issued_used_qty() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.write_completed_dryer_transfer_activity_events() FROM authenticated;

-- 3. Indexes on linking columns, so lookups and deletes stay fast as data grows.
CREATE INDEX IF NOT EXISTS idx_analysis_records_created_by ON public.analysis_records (created_by);
CREATE INDEX IF NOT EXISTS idx_analysis_records_updated_by ON public.analysis_records (updated_by);
CREATE INDEX IF NOT EXISTS idx_collections_created_by ON public.collections (created_by);
CREATE INDEX IF NOT EXISTS idx_collections_customer_id ON public.collections (customer_id);
CREATE INDEX IF NOT EXISTS idx_cooked_plant_batch_sources_dried_plant_batch_id ON public.cooked_plant_batch_sources (dried_plant_batch_id);
CREATE INDEX IF NOT EXISTS idx_cooked_plant_batch_sources_paddy_batch_id ON public.cooked_plant_batch_sources (paddy_batch_id);
CREATE INDEX IF NOT EXISTS idx_cooked_plant_batch_sources_plant_batch_id ON public.cooked_plant_batch_sources (plant_batch_id);
CREATE INDEX IF NOT EXISTS idx_cooked_plant_batch_sources_source_paddy_silo_id ON public.cooked_plant_batch_sources (source_paddy_silo_id);
CREATE INDEX IF NOT EXISTS idx_cooked_plant_batches_cooker_plant_batch_id ON public.cooked_plant_batches (cooker_plant_batch_id);
CREATE INDEX IF NOT EXISTS idx_cooked_plant_batches_paddy_batch_id ON public.cooked_plant_batches (paddy_batch_id);
CREATE INDEX IF NOT EXISTS idx_cooker_analysis_records_created_by ON public.cooker_analysis_records (created_by);
CREATE INDEX IF NOT EXISTS idx_cooker_holding_entries_plant_batch_id ON public.cooker_holding_entries (plant_batch_id);
CREATE INDEX IF NOT EXISTS idx_cooker_operation_sources_paddy_issued_for_production_id ON public.cooker_operation_sources (paddy_issued_for_production_id);
CREATE INDEX IF NOT EXISTS idx_cooker_operations_paddy_issued_for_production_id ON public.cooker_operations (paddy_issued_for_production_id);
CREATE INDEX IF NOT EXISTS idx_cooker_operations_plant_batch_id ON public.cooker_operations (plant_batch_id);
CREATE INDEX IF NOT EXISTS idx_cooker_unload_batches_cooked_plant_batch_id ON public.cooker_unload_batches (cooked_plant_batch_id);
CREATE INDEX IF NOT EXISTS idx_cooker_unload_batches_cooker_id ON public.cooker_unload_batches (cooker_id);
CREATE INDEX IF NOT EXISTS idx_cooker_unload_destinations_target_silo_id ON public.cooker_unload_destinations (target_silo_id);
CREATE INDEX IF NOT EXISTS idx_dryer_holding_entries_plant_batch_id ON public.dryer_holding_entries (plant_batch_id);
CREATE INDEX IF NOT EXISTS idx_drying_events_dryer_id ON public.drying_events (dryer_id);
CREATE INDEX IF NOT EXISTS idx_drying_events_paddy_issued_for_production_id ON public.drying_events (paddy_issued_for_production_id);
CREATE INDEX IF NOT EXISTS idx_drying_events_paddy_silo_id ON public.drying_events (paddy_silo_id);
CREATE INDEX IF NOT EXISTS idx_drying_events_unload_silo_id ON public.drying_events (unload_silo_id);
CREATE INDEX IF NOT EXISTS idx_expenses_created_by ON public.expenses (created_by);
CREATE INDEX IF NOT EXISTS idx_godown_lots_batch_id ON public.godown_lots (batch_id);
CREATE INDEX IF NOT EXISTS idx_godown_lots_source_event_id ON public.godown_lots (source_event_id);
CREATE INDEX IF NOT EXISTS idx_godown_lots_storage_place_id ON public.godown_lots (storage_place_id);
CREATE INDEX IF NOT EXISTS idx_govt_obligations_agency_id ON public.govt_obligations (agency_id);
CREATE INDEX IF NOT EXISTS idx_govt_obligations_batch_id ON public.govt_obligations (batch_id);
CREATE INDEX IF NOT EXISTS idx_input_batch_timeline_actor_id ON public.input_batch_timeline (actor_id);
CREATE INDEX IF NOT EXISTS idx_interest_calculations_created_by ON public.interest_calculations (created_by);
CREATE INDEX IF NOT EXISTS idx_loans_created_by ON public.loans (created_by);
CREATE INDEX IF NOT EXISTS idx_loans_party_id ON public.loans (party_id);
CREATE INDEX IF NOT EXISTS idx_mill_analysis_records_created_by ON public.mill_analysis_records (created_by);
CREATE INDEX IF NOT EXISTS idx_mill_transfers_paddy_batch_id ON public.mill_transfers (paddy_batch_id);
CREATE INDEX IF NOT EXISTS idx_mill_transfers_paddy_issued_for_production_id ON public.mill_transfers (paddy_issued_for_production_id);
CREATE INDEX IF NOT EXISTS idx_mill_transfers_source_event_id ON public.mill_transfers (source_event_id);
CREATE INDEX IF NOT EXISTS idx_paddy_batches_govt_agency_id ON public.paddy_batches (govt_agency_id);
CREATE INDEX IF NOT EXISTS idx_paddy_intakes_batch_id ON public.paddy_intakes (batch_id);
CREATE INDEX IF NOT EXISTS idx_paddy_intakes_created_by ON public.paddy_intakes (created_by);
CREATE INDEX IF NOT EXISTS idx_paddy_intakes_truck_owner_party_id ON public.paddy_intakes (truck_owner_party_id);
CREATE INDEX IF NOT EXISTS idx_paddy_issued_for_production_delete_actions_deleted_by ON public.paddy_issued_for_production_delete_actions (deleted_by);
CREATE INDEX IF NOT EXISTS idx_paddy_issued_for_production_delete_actions_paddy_issued_for ON public.paddy_issued_for_production_delete_actions (paddy_issued_for_production_id);
CREATE INDEX IF NOT EXISTS idx_paddy_issued_for_production_deleted_by ON public.paddy_issued_for_production (deleted_by);
CREATE INDEX IF NOT EXISTS idx_paddy_issued_for_production_issued_by ON public.paddy_issued_for_production (issued_by);
CREATE INDEX IF NOT EXISTS idx_paddy_production_issues_created_by ON public.paddy_production_issues (created_by);
CREATE INDEX IF NOT EXISTS idx_parties_updated_by ON public.parties (updated_by);
CREATE INDEX IF NOT EXISTS idx_plant_batch_source_allocations_source_issue_id ON public.plant_batch_source_allocations (source_issue_id);
CREATE INDEX IF NOT EXISTS idx_plant_batches_paddy_batch_id ON public.plant_batches (paddy_batch_id);
CREATE INDEX IF NOT EXISTS idx_polishing_batches_completed_by ON public.polishing_batches (completed_by);
CREATE INDEX IF NOT EXISTS idx_procurements_batch_id ON public.procurements (batch_id);
CREATE INDEX IF NOT EXISTS idx_procurements_created_by ON public.procurements (created_by);
CREATE INDEX IF NOT EXISTS idx_procurements_supplier_id ON public.procurements (supplier_id);
CREATE INDEX IF NOT EXISTS idx_production_runs_batch_id ON public.production_runs (batch_id);
CREATE INDEX IF NOT EXISTS idx_production_runs_batti_id ON public.production_runs (batti_id);
CREATE INDEX IF NOT EXISTS idx_production_runs_created_by ON public.production_runs (created_by);
CREATE INDEX IF NOT EXISTS idx_production_runs_paddy_issued_for_production_id ON public.production_runs (paddy_issued_for_production_id);
CREATE INDEX IF NOT EXISTS idx_production_runs_paddy_silo_id ON public.production_runs (paddy_silo_id);
CREATE INDEX IF NOT EXISTS idx_production_runs_rice_silo_id ON public.production_runs (rice_silo_id);
CREATE INDEX IF NOT EXISTS idx_rice_batches_current_silo_id ON public.rice_batches (current_silo_id);
CREATE INDEX IF NOT EXISTS idx_rice_batches_source_mill_batch_id ON public.rice_batches (source_mill_batch_id);
CREATE INDEX IF NOT EXISTS idx_rice_batches_source_production_run_id ON public.rice_batches (source_production_run_id);
CREATE INDEX IF NOT EXISTS idx_rice_batches_source_rice_batch_id ON public.rice_batches (source_rice_batch_id);
CREATE INDEX IF NOT EXISTS idx_sales_agency_id ON public.sales (agency_id);
CREATE INDEX IF NOT EXISTS idx_sales_created_by ON public.sales (created_by);
CREATE INDEX IF NOT EXISTS idx_sales_customer_id ON public.sales (customer_id);
CREATE INDEX IF NOT EXISTS idx_storage_activity_events_plant_batch_id ON public.storage_activity_events (plant_batch_id);
CREATE INDEX IF NOT EXISTS idx_supplier_payments_created_by ON public.supplier_payments (created_by);
CREATE INDEX IF NOT EXISTS idx_supplier_payments_supplier_id ON public.supplier_payments (supplier_id);


-- ===== rebuilt/01_before_plant.sql =====
-- Pieces the app uses that the repository's SQL files do not define, rebuilt from the
-- app's code and its type list. Applied before the plant files, which call them.

-- Staff: an account the Owner gave a role.
CREATE OR REPLACE FUNCTION public.is_staff(_user_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE SECURITY DEFINER
SET search_path TO 'public'
AS $$
  SELECT EXISTS (SELECT 1 FROM public.user_roles AS r WHERE r.user_id = _user_id)
$$;
REVOKE ALL ON FUNCTION public.is_staff(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_staff(uuid) TO authenticated, service_role;

-- The sign-in page asks whether the mill already has an Owner; it answers yes or no only.
CREATE OR REPLACE FUNCTION public.owner_exists()
RETURNS boolean
LANGUAGE sql
STABLE SECURITY DEFINER
SET search_path TO 'public'
AS $$
  SELECT EXISTS (SELECT 1 FROM public.user_roles AS r WHERE r.role = 'owner')
$$;
REVOKE ALL ON FUNCTION public.owner_exists() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.owner_exists() TO anon, authenticated, service_role;

-- "Half-Boiled", "half_boiled" and " half  boiled " are the same text.
CREATE OR REPLACE FUNCTION public.mill_process_token(p_value text)
RETURNS text
LANGUAGE sql
IMMUTABLE
SET search_path TO 'public'
AS $$
  SELECT regexp_replace(lower(btrim(COALESCE(p_value, ''))), '[\s\-_]+', ' ', 'g')
$$;
REVOKE ALL ON FUNCTION public.mill_process_token(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.mill_process_token(text) TO authenticated, service_role;

ALTER TABLE public.dryer_holding_entries ADD COLUMN IF NOT EXISTS transferred_at timestamptz;

-- Alert and time-check switches in Settings.
ALTER TABLE public.mill_settings
  ADD COLUMN IF NOT EXISTS alert_variety_mismatch boolean NOT NULL DEFAULT true,
  ADD COLUMN IF NOT EXISTS alert_process_mismatch boolean NOT NULL DEFAULT true,
  ADD COLUMN IF NOT EXISTS alert_process_done_mismatch boolean NOT NULL DEFAULT true,
  ADD COLUMN IF NOT EXISTS alert_route_departure boolean NOT NULL DEFAULT true,
  ADD COLUMN IF NOT EXISTS first_dry_matters boolean NOT NULL DEFAULT true,
  ADD COLUMN IF NOT EXISTS time_check_dry boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS time_check_boil boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS time_check_steam boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS time_tolerance_dry_min integer NOT NULL DEFAULT 15,
  ADD COLUMN IF NOT EXISTS time_tolerance_boil_min integer NOT NULL DEFAULT 15,
  ADD COLUMN IF NOT EXISTS time_tolerance_steam_min integer NOT NULL DEFAULT 15;

-- The mill's paddy processes, edited in Settings.
CREATE TABLE public.mill_processes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  process_key text NOT NULL UNIQUE,
  name text NOT NULL,
  sort_order integer NOT NULL DEFAULT 0,
  is_active boolean NOT NULL DEFAULT true,
  needs_cooking boolean NOT NULL DEFAULT false,
  aliases text[] NOT NULL DEFAULT '{}',
  route jsonb NOT NULL DEFAULT '[]'::jsonb,
  route_times jsonb NOT NULL DEFAULT '[]'::jsonb,
  first_dry_optional boolean NOT NULL DEFAULT false,
  updated_by uuid,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.mill_processes TO authenticated;
GRANT ALL ON public.mill_processes TO service_role;
ALTER TABLE public.mill_processes ENABLE ROW LEVEL SECURITY;
CREATE POLICY mill_processes_staff_all ON public.mill_processes FOR ALL TO authenticated
  USING ((SELECT public.is_staff((SELECT auth.uid()))))
  WITH CHECK ((SELECT public.is_staff((SELECT auth.uid()))));

-- Which containers grain may move into from each kind of container.
CREATE TABLE public.transfer_destination_rules (
  source_type text PRIMARY KEY,
  destination_types text[] NOT NULL DEFAULT '{}',
  excluded_ids uuid[] NOT NULL DEFAULT '{}',
  updated_by uuid DEFAULT auth.uid(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.transfer_destination_rules TO authenticated;
GRANT ALL ON public.transfer_destination_rules TO service_role;
ALTER TABLE public.transfer_destination_rules ENABLE ROW LEVEL SECURITY;
CREATE POLICY transfer_destination_rules_staff_all ON public.transfer_destination_rules FOR ALL TO authenticated
  USING ((SELECT public.is_staff((SELECT auth.uid()))))
  WITH CHECK ((SELECT public.is_staff((SELECT auth.uid()))));

-- A movement someone went ahead with despite a mismatch warning.
CREATE TABLE public.grain_mismatch_events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  created_by uuid NOT NULL,
  created_by_name text NOT NULL DEFAULT '',
  movement text NOT NULL,
  destination_place_id uuid REFERENCES public.storage_places(id) ON DELETE SET NULL,
  destination_name text NOT NULL,
  kinds text[] NOT NULL DEFAULT '{}',
  inside text[] NOT NULL DEFAULT '{}',
  incoming text[] NOT NULL DEFAULT '{}',
  notified boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX grain_mismatch_events_created_at_idx ON public.grain_mismatch_events (created_at DESC);
CREATE INDEX grain_mismatch_events_destination_place_id_idx ON public.grain_mismatch_events (destination_place_id);
GRANT SELECT, INSERT ON public.grain_mismatch_events TO authenticated;
GRANT ALL ON public.grain_mismatch_events TO service_role;
ALTER TABLE public.grain_mismatch_events ENABLE ROW LEVEL SECURITY;
CREATE POLICY grain_mismatch_events_staff_read ON public.grain_mismatch_events FOR SELECT TO authenticated
  USING ((SELECT public.is_staff((SELECT auth.uid()))));
CREATE POLICY grain_mismatch_events_staff_add ON public.grain_mismatch_events FOR INSERT TO authenticated
  WITH CHECK (created_by = (SELECT auth.uid()) AND (SELECT public.is_staff((SELECT auth.uid()))));

-- A batch sent off its planned route, with its route warnings turned off.
CREATE TABLE public.route_departure_events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  created_by uuid NOT NULL,
  created_by_name text NOT NULL DEFAULT '',
  batch_ids uuid[] NOT NULL DEFAULT '{}',
  next_step text NOT NULL,
  notices text[] NOT NULL DEFAULT '{}',
  muted boolean NOT NULL DEFAULT true,
  notified boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX route_departure_events_created_at_idx ON public.route_departure_events (created_at DESC);
CREATE INDEX route_departure_events_batch_ids_idx ON public.route_departure_events USING gin (batch_ids);
GRANT SELECT, INSERT ON public.route_departure_events TO authenticated;
GRANT ALL ON public.route_departure_events TO service_role;
ALTER TABLE public.route_departure_events ENABLE ROW LEVEL SECURITY;
CREATE POLICY route_departure_events_staff_read ON public.route_departure_events FOR SELECT TO authenticated
  USING ((SELECT public.is_staff((SELECT auth.uid()))));
CREATE POLICY route_departure_events_staff_add ON public.route_departure_events FOR INSERT TO authenticated
  WITH CHECK (created_by = (SELECT auth.uid()) AND (SELECT public.is_staff((SELECT auth.uid()))));

-- Rows set aside by the server; nobody reaches it from the app.
CREATE TABLE public.uploaded_rows_archive (
  archive_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  source_table text NOT NULL,
  row_data jsonb NOT NULL,
  archived_at timestamptz NOT NULL DEFAULT now()
);
GRANT ALL ON public.uploaded_rows_archive TO service_role;
ALTER TABLE public.uploaded_rows_archive ENABLE ROW LEVEL SECURITY;


-- ===== plant_all.sql =====
ALTER TABLE public.dryer_holding_entries ADD COLUMN IF NOT EXISTS transferred_at timestamptz;
-- ===== plant/01_dryer_lifecycle.sql
-- Plant: one consistent dryer lifecycle (issue -> transfer -> start/stop -> unload to silo)
-- that carries process, variety and process times with the paddy.

ALTER TABLE public.plant_batches
  ADD COLUMN IF NOT EXISTS process text,
  ADD COLUMN IF NOT EXISTS variety text;
ALTER TABLE public.dried_plant_batches
  ADD COLUMN IF NOT EXISTS process text,
  ADD COLUMN IF NOT EXISTS variety text;

-- ---------------------------------------------------------------------------
-- Shared helpers
-- ---------------------------------------------------------------------------

-- Process and variety of whatever batch a source allocation points at.
CREATE OR REPLACE FUNCTION public.resolve_source_batch_metadata(p_batch_id uuid, p_issue_id uuid DEFAULT NULL)
RETURNS TABLE(process text, variety text)
LANGUAGE plpgsql
STABLE
SET search_path TO 'public'
AS $function$
#variable_conflict use_column
DECLARE
  v_process text;
  v_variety text;
BEGIN
  IF p_batch_id IS NOT NULL THEN
    SELECT NULLIF(lower(trim(b.process)), ''), NULLIF(trim(b.variety), '')
    INTO v_process, v_variety
    FROM public.paddy_batches AS b WHERE b.id = p_batch_id;
    IF FOUND THEN
      IF v_process IS NULL THEN
        SELECT NULLIF(lower(trim(i.process)), '') INTO v_process
        FROM public.paddy_issued_for_production AS i
        WHERE (i.id = p_issue_id OR i.batch_id = p_batch_id)
          AND COALESCE(i.is_deleted, false) = false
          AND NULLIF(trim(i.process), '') IS NOT NULL
        ORDER BY (i.id IS NOT DISTINCT FROM p_issue_id) DESC, i.issued_at DESC NULLS LAST
        LIMIT 1;
      END IF;
      RETURN QUERY SELECT v_process, v_variety;
      RETURN;
    END IF;

    SELECT NULLIF(lower(trim(pb.process)), ''), NULLIF(trim(pb.variety), '')
    INTO v_process, v_variety
    FROM public.plant_batches AS pb WHERE pb.id = p_batch_id;
    IF FOUND THEN RETURN QUERY SELECT v_process, v_variety; RETURN; END IF;

    SELECT NULLIF(lower(trim(d.process)), ''), NULLIF(trim(d.variety), '')
    INTO v_process, v_variety
    FROM public.dried_plant_batches AS d WHERE d.id = p_batch_id;
    IF FOUND THEN RETURN QUERY SELECT v_process, v_variety; RETURN; END IF;

    SELECT NULLIF(lower(trim(c.process)), ''), NULLIF(NULLIF(NULLIF(trim(c.variety), ''), 'Unknown'), 'Mixed')
    INTO v_process, v_variety
    FROM public.cooked_plant_batches AS c WHERE c.id = p_batch_id;
    IF FOUND THEN RETURN QUERY SELECT v_process, v_variety; RETURN; END IF;

    SELECT NULLIF(lower(trim(c.process)), ''), NULLIF(NULLIF(NULLIF(trim(c.variety), ''), 'Unknown'), 'Mixed')
    INTO v_process, v_variety
    FROM public.cooker_plant_batches AS c WHERE c.id = p_batch_id;
    IF FOUND THEN RETURN QUERY SELECT v_process, v_variety; RETURN; END IF;
  END IF;

  IF p_issue_id IS NOT NULL THEN
    SELECT NULLIF(lower(trim(i.process)), ''), NULLIF(trim(b.variety), '')
    INTO v_process, v_variety
    FROM public.paddy_issued_for_production AS i
    LEFT JOIN public.paddy_batches AS b ON b.id = i.batch_id
    WHERE i.id = p_issue_id;
  END IF;
  RETURN QUERY SELECT v_process, v_variety;
END;
$function$;

-- Keep each plant batch labelled with the process and variety of what went into it.
CREATE OR REPLACE FUNCTION public.sync_plant_batch_metadata()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_process text;
  v_variety text;
BEGIN
  SELECT string_agg(DISTINCT src.process, ', '), string_agg(DISTINCT src.variety, ', ')
  INTO v_process, v_variety
  FROM (
    SELECT
      COALESCE(meta.process, NULLIF(lower(trim(silo.loading_process)), '')) AS process,
      COALESCE(meta.variety, NULLIF(trim(silo.loading_variety), '')) AS variety
    FROM public.plant_batch_source_allocations AS allocation
    LEFT JOIN public.storage_places AS silo ON silo.id = allocation.source_silo_id
    LEFT JOIN LATERAL public.resolve_source_batch_metadata(
      allocation.source_batch_id, allocation.source_issue_id
    ) AS meta ON true
    WHERE allocation.plant_batch_id = NEW.plant_batch_id
  ) AS src;

  UPDATE public.plant_batches
  SET process = COALESCE(v_process, process),
      variety = COALESCE(v_variety, variety),
      updated_at = now()
  WHERE id = NEW.plant_batch_id;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS trg_sync_plant_batch_metadata ON public.plant_batch_source_allocations;
CREATE TRIGGER trg_sync_plant_batch_metadata
AFTER INSERT ON public.plant_batch_source_allocations
FOR EACH ROW EXECUTE FUNCTION public.sync_plant_batch_metadata();

-- Total drying, boiling and steaming time a batch has been through, following where it came from.
CREATE OR REPLACE FUNCTION public.batch_process_seconds(p_batch_id uuid, p_depth integer DEFAULT 0)
RETURNS TABLE(dry_seconds bigint, boil_seconds bigint, steam_seconds bigint)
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
  IF p_batch_id IS NULL OR p_depth > 8 THEN
    RETURN QUERY SELECT 0::bigint, 0::bigint, 0::bigint;
    RETURN;
  END IF;

  IF EXISTS (SELECT 1 FROM public.dried_plant_batches AS d WHERE d.id = p_batch_id) THEN
    SELECT COALESCE(SUM(EXTRACT(EPOCH FROM (COALESCE(r.ended_at, now()) - r.started_at))), 0)::bigint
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
        COALESCE(SUM(EXTRACT(EPOCH FROM (COALESCE(r.ended_at, now()) - r.started_at)))
          FILTER (WHERE r.process_done = 'boiled'), 0)::bigint,
        COALESCE(SUM(EXTRACT(EPOCH FROM (COALESCE(r.ended_at, now()) - r.started_at)))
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

  FOREACH v_source IN ARRAY v_sources
  LOOP
    CONTINUE WHEN v_source IS NULL OR v_source = p_batch_id;
    SELECT t.dry_seconds, t.boil_seconds, t.steam_seconds INTO v_child
    FROM public.batch_process_seconds(v_source, p_depth + 1) AS t;
    -- Sources that were merged ran side by side, so the longest one counts.
    v_child_dry := GREATEST(v_child_dry, COALESCE(v_child.dry_seconds, 0));
    v_child_boil := GREATEST(v_child_boil, COALESCE(v_child.boil_seconds, 0));
    v_child_steam := GREATEST(v_child_steam, COALESCE(v_child.steam_seconds, 0));
  END LOOP;

  RETURN QUERY SELECT v_dry + v_child_dry, v_boil + v_child_boil, v_steam + v_child_steam;
END;
$function$;

CREATE OR REPLACE FUNCTION public.format_process_done(p_batch_id uuid, p_done text DEFAULT NULL)
RETURNS text
LANGUAGE sql
STABLE
SET search_path TO 'public'
AS $function$
  SELECT
    CASE WHEN NULLIF(trim(COALESCE(p_done, '')), '') IS NOT NULL
      THEN 'Done-' || initcap(trim(p_done)) || ' • ' ELSE '' END
    || 'Dry-' || to_char((t.dry_seconds || ' seconds')::interval, 'HH24:MI:SS')
    || ' • Boil-' || to_char((t.boil_seconds || ' seconds')::interval, 'HH24:MI:SS')
    || ' • Steam-' || to_char((t.steam_seconds || ' seconds')::interval, 'HH24:MI:SS')
  FROM public.batch_process_seconds(p_batch_id) AS t;
$function$;

CREATE OR REPLACE FUNCTION public.dryer_holding_metadata(p_dryer_id uuid, p_include_holding_id uuid DEFAULT NULL::uuid)
RETURNS TABLE(process text, variety text)
LANGUAGE sql
STABLE
SET search_path TO 'public'
AS $function$
  SELECT string_agg(DISTINCT NULLIF(trim(pb.process), ''), ', '),
         string_agg(DISTINCT NULLIF(trim(pb.variety), ''), ', ')
  FROM public.dryer_holding_entries AS holding
  JOIN public.plant_batches AS pb ON pb.id = holding.plant_batch_id
  WHERE holding.dryer_id = p_dryer_id
    AND holding.status = 'open'
    AND (holding.transferred_at IS NOT NULL OR holding.id = p_include_holding_id);
$function$;

-- A dryer holds what is left of its dried batches plus anything transferred in and not yet started.
CREATE OR REPLACE FUNCTION public.reconcile_dryer_storage_quantity(p_dryer_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
BEGIN
  UPDATE public.storage_places
  SET quantity = COALESCE((
        SELECT SUM(GREATEST(0, COALESCE(dpb.remaining_quantity, dpb.total_quantity - COALESCE(dpb.unloaded_quantity, 0))))
        FROM public.dried_plant_batches dpb
        WHERE dpb.dryer_id = p_dryer_id
      ), 0) + COALESCE((
        SELECT SUM(holding.quantity)
        FROM public.dryer_holding_entries AS holding
        WHERE holding.dryer_id = p_dryer_id
          AND holding.status = 'open'
          AND holding.transferred_at IS NOT NULL
      ), 0)
  WHERE id = p_dryer_id;
END;
$function$;

-- ---------------------------------------------------------------------------
-- Transfer complete: silo -> dryer
-- ---------------------------------------------------------------------------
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
  v_order integer := 0;
BEGIN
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
    SELECT place.quantity INTO v_source_quantity
    FROM public.storage_places AS place
    WHERE place.id = v_allocation.source_silo_id
      AND place.type IN ('paddy_silo', 'mill_paddy_silo')
    FOR UPDATE;
    IF NOT FOUND OR COALESCE(v_source_quantity, 0) < v_allocation.quantity THEN
      RAISE EXCEPTION 'Source silo does not have enough quantity';
    END IF;
    UPDATE public.storage_places
    SET quantity = COALESCE(quantity, 0) - v_allocation.quantity,
        activity_status = 'holding'
    WHERE id = v_allocation.source_silo_id;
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
      v_allocation.quantity, 'qtl', v_allocation.source_silo_id, v_holding.dryer_id, v_event_at,
      jsonb_build_object('plant_batch_id', v_holding.plant_batch_id, 'holding_entry_id', v_holding.id,
        'process', v_plant_batch.process, 'variety', v_plant_batch.variety, 'lifecycle_version', 'clean_v1'),
      auth.uid(), v_holding.plant_batch_id
    ),
    (
      v_holding.dryer_id, 'loaded', 'issue_to_dryer', v_holding.id,
      v_allocation.quantity, 'qtl', v_allocation.source_silo_id, v_holding.dryer_id, v_event_at,
      jsonb_build_object('plant_batch_id', v_holding.plant_batch_id, 'holding_entry_id', v_holding.id,
        'process', v_plant_batch.process, 'variety', v_plant_batch.variety, 'lifecycle_version', 'clean_v1'),
      auth.uid(), v_holding.plant_batch_id
    );
  END LOOP;

  IF v_total_quantity <= 0 OR v_total_quantity <> v_holding.quantity THEN
    RAISE EXCEPTION 'Holding quantity does not match source allocations';
  END IF;

  UPDATE public.dryer_holding_entries
  SET transferred_at = v_event_at
  WHERE id = v_holding.id;

  UPDATE public.storage_places AS place
  SET quantity = COALESCE(place.quantity, 0) + v_total_quantity,
      activity_status = CASE WHEN place.dryer_operating_status = 'running' THEN place.activity_status ELSE 'holding' END,
      drying_status = 'holding',
      loaded_at = v_event_at,
      loading_process = COALESCE(meta.process, place.loading_process),
      loading_variety = COALESCE(meta.variety, place.loading_variety)
  FROM (SELECT m.process, m.variety FROM public.dryer_holding_metadata(v_holding.dryer_id, v_holding.id) AS m) AS meta
  WHERE place.id = v_holding.dryer_id;

  RETURN true;
END;
$function$;

-- ---------------------------------------------------------------------------
-- Start / stop
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.start_dryer_load(p_dryer_id uuid, p_target_duration_seconds integer DEFAULT NULL::integer)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_run_id uuid;
  v_event_at timestamptz := now();
  v_holding_ids uuid[];
  v_holding_quantity numeric := 0;
  v_batch public.dried_plant_batches;
  v_batch_id uuid;
  v_batch_number integer;
  v_run_number integer;
  v_plant_batch_id uuid;
  v_process text;
  v_variety text;
BEGIN
  SELECT run.id INTO v_run_id
  FROM public.dryer_runs AS run
  WHERE run.dryer_id = p_dryer_id AND run.ended_at IS NULL
  ORDER BY run.started_at DESC
  LIMIT 1
  FOR UPDATE;
  IF v_run_id IS NOT NULL THEN
    RETURN v_run_id;
  END IF;

  PERFORM 1 FROM public.storage_places WHERE id = p_dryer_id AND type = 'dryer' FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Dryer not found';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.active_unload_batches AS unload
    WHERE unload.dryer_id = p_dryer_id AND unload.status = 'transfer_pending'
  ) THEN
    RAISE EXCEPTION 'Complete the pending unload from this Dryer before starting it';
  END IF;

  PERFORM 1
  FROM public.dryer_holding_entries AS holding
  WHERE holding.dryer_id = p_dryer_id AND holding.status = 'open'
  FOR UPDATE;

  SELECT array_agg(holding.id ORDER BY holding.transferred_at, holding.entered_at, holding.id),
         COALESCE(SUM(holding.quantity), 0)
  INTO v_holding_ids, v_holding_quantity
  FROM public.dryer_holding_entries AS holding
  WHERE holding.dryer_id = p_dryer_id
    AND holding.status = 'open'
    AND holding.transferred_at IS NOT NULL;

  -- What is already in the dryer from an earlier run and not yet unloaded.
  SELECT batch.* INTO v_batch
  FROM public.dried_plant_batches AS batch
  WHERE batch.dryer_id = p_dryer_id
    AND COALESCE(batch.remaining_quantity, batch.total_quantity - COALESCE(batch.unloaded_quantity, 0)) > 0
  ORDER BY batch.started_at DESC, batch.created_at DESC
  LIMIT 1
  FOR UPDATE;
  v_batch_id := v_batch.id;

  IF v_batch_id IS NULL AND COALESCE(v_holding_quantity, 0) <= 0 THEN
    IF EXISTS (
      SELECT 1 FROM public.dryer_holding_entries AS holding
      WHERE holding.dryer_id = p_dryer_id AND holding.status = 'open'
    ) THEN
      RAISE EXCEPTION 'Complete the transfer to this Dryer before starting it';
    END IF;
    RAISE EXCEPTION 'This Dryer is empty. Issue paddy to it and complete the transfer first';
  END IF;

  -- Close the holdings first so the dryer quantity is not counted twice.
  IF COALESCE(v_holding_quantity, 0) > 0 THEN
    UPDATE public.dryer_holding_entries
    SET status = 'closed', closed_at = v_event_at
    WHERE id = ANY(v_holding_ids);
  END IF;

  IF v_batch_id IS NULL THEN
    v_batch_number := nextval('public.dried_plant_batch_seq');
    INSERT INTO public.dried_plant_batches(
      dryer_id, batch_number, total_quantity, unloaded_quantity, status,
      started_at, lifecycle_version
    ) VALUES (
      p_dryer_id, v_batch_number, v_holding_quantity, 0, 'active', v_event_at, 'clean_v1'
    )
    RETURNING id INTO v_batch_id;
  ELSE
    v_batch_number := v_batch.batch_number;
    IF COALESCE(v_holding_quantity, 0) > 0 THEN
      UPDATE public.dried_plant_batches
      SET total_quantity = total_quantity + v_holding_quantity,
          status = 'active', completed_at = NULL, updated_at = v_event_at
      WHERE id = v_batch_id;
    END IF;
  END IF;

  v_run_id := gen_random_uuid();

  -- The run is filed under the first plant batch that went into this dried batch.
  SELECT source.plant_batch_id INTO v_plant_batch_id
  FROM public.dried_plant_batch_sources AS source
  WHERE source.dried_plant_batch_id = v_batch_id AND source.plant_batch_id IS NOT NULL
  ORDER BY source.created_at, source.id
  LIMIT 1;
  IF v_plant_batch_id IS NULL THEN
    SELECT holding.plant_batch_id INTO v_plant_batch_id
    FROM public.dryer_holding_entries AS holding
    WHERE holding.id = ANY(COALESCE(v_holding_ids, ARRAY[]::uuid[]))
    ORDER BY holding.transferred_at, holding.entered_at, holding.id
    LIMIT 1;
  END IF;

  SELECT COALESCE(MAX(run.run_number), 0) + 1 INTO v_run_number
  FROM public.dryer_runs AS run
  WHERE run.dried_plant_batch_id = v_batch_id;

  INSERT INTO public.dryer_runs(
    id, dryer_id, plant_batch_id, dried_plant_batch_id, started_at, run_number, batch_number,
    target_duration_seconds, lifecycle_version
  ) VALUES (
    v_run_id, p_dryer_id, v_plant_batch_id, v_batch_id, v_event_at, v_run_number, v_batch_number,
    NULLIF(p_target_duration_seconds, 0), 'clean_v1'
  );

  IF COALESCE(v_holding_quantity, 0) > 0 THEN
    INSERT INTO public.dried_plant_batch_sources(
      dried_plant_batch_id, dryer_run_id, plant_batch_id, source_quantity
    )
    SELECT v_batch_id, v_run_id, holding.plant_batch_id, holding.quantity
    FROM public.dryer_holding_entries AS holding
    WHERE holding.id = ANY(v_holding_ids);
  END IF;

  SELECT string_agg(DISTINCT NULLIF(trim(pb.process), ''), ', '),
         string_agg(DISTINCT NULLIF(trim(pb.variety), ''), ', ')
  INTO v_process, v_variety
  FROM public.dried_plant_batch_sources AS source
  JOIN public.plant_batches AS pb ON pb.id = source.plant_batch_id
  WHERE source.dried_plant_batch_id = v_batch_id;

  UPDATE public.dried_plant_batches
  SET dryer_run_id = COALESCE(dryer_run_id, v_run_id),
      source_load_id = COALESCE(source_load_id, v_run_id),
      process = COALESCE(v_process, process),
      variety = COALESCE(v_variety, variety),
      updated_at = v_event_at
  WHERE id = v_batch_id;

  UPDATE public.analysis_records AS analysis
  SET processing_load_id = v_run_id
  WHERE analysis.plant_batch_id IN (
      SELECT holding.plant_batch_id FROM public.dryer_holding_entries AS holding
      WHERE holding.id = ANY(COALESCE(v_holding_ids, ARRAY[]::uuid[]))
    )
    AND analysis.processing_load_id IS NULL
    AND analysis.analysis_scope <> 'combined';

  PERFORM public.reconcile_dryer_storage_quantity(p_dryer_id);

  UPDATE public.storage_places
  SET activity_status = 'drying',
      dryer_operating_status = 'running',
      drying_status = 'holding',
      drying_started_at = v_event_at,
      drying_completed_at = NULL,
      loading_process = COALESCE(v_process, loading_process),
      loading_variety = COALESCE(v_variety, loading_variety)
  WHERE id = p_dryer_id;

  INSERT INTO public.storage_activity_events(
    physical_place_id, event_type, workflow_type, workflow_id, quantity, unit,
    destination_place_id, event_at, metadata, created_by, plant_batch_id, processing_load_id, output_batch_id
  )
  SELECT p_dryer_id, 'drying_started', 'drying', v_run_id, place.quantity, 'qtl',
    p_dryer_id, v_event_at,
    jsonb_build_object('process', v_process, 'variety', v_variety,
      'dried_plant_batch_id', v_batch_id, 'batch_number', v_batch_number, 'run_number', v_run_number),
    auth.uid(), v_plant_batch_id, v_run_id, v_batch_id
  FROM public.storage_places AS place WHERE place.id = p_dryer_id;

  RETURN v_run_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.stop_dryer_run(p_dryer_id uuid)
RETURNS TABLE(dried_plant_batch_id uuid, plant_batch_id uuid, dryer_id uuid, started_at timestamp with time zone, ended_at timestamp with time zone, run_number integer)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
#variable_conflict use_column
DECLARE
  v_run record;
  v_ended_at timestamptz := now();
BEGIN
  SELECT dr.* INTO v_run
  FROM public.dryer_runs AS dr
  WHERE dr.dryer_id = p_dryer_id AND dr.ended_at IS NULL
  ORDER BY dr.started_at DESC
  LIMIT 1
  FOR UPDATE;

  IF v_run.id IS NULL THEN
    UPDATE public.storage_places AS sp
    SET dryer_operating_status = 'off',
        activity_status = CASE WHEN sp.activity_status = 'drying' THEN 'holding' ELSE sp.activity_status END
    WHERE sp.id = p_dryer_id;
    RETURN QUERY SELECT NULL::uuid, NULL::uuid, p_dryer_id, NULL::timestamptz, NULL::timestamptz, NULL::integer;
    RETURN;
  END IF;

  UPDATE public.dryer_runs AS dr
  SET ended_at = v_ended_at,
      actual_duration_seconds = GREATEST(0, EXTRACT(EPOCH FROM (v_ended_at - dr.started_at))::integer)
  WHERE dr.id = v_run.id;

  -- The dried batch stays in the dryer, ready to be dried again or unloaded.
  UPDATE public.dried_plant_batches AS dpb
  SET updated_at = v_ended_at
  WHERE dpb.id = v_run.dried_plant_batch_id;

  UPDATE public.storage_places AS sp
  SET dryer_operating_status = 'off',
      activity_status = 'holding',
      drying_status = 'holding',
      drying_completed_at = v_ended_at
  WHERE sp.id = p_dryer_id;

  INSERT INTO public.storage_activity_events(
    physical_place_id, event_type, workflow_type, workflow_id, quantity, unit,
    destination_place_id, event_at, metadata, created_by, plant_batch_id, processing_load_id, output_batch_id
  )
  SELECT p_dryer_id, 'drying_completed', 'drying', v_run.id, place.quantity, 'qtl',
    p_dryer_id, v_ended_at,
    jsonb_build_object(
      'dried_plant_batch_id', v_run.dried_plant_batch_id,
      'run_number', v_run.run_number,
      'duration_seconds', GREATEST(0, EXTRACT(EPOCH FROM (v_ended_at - v_run.started_at))::integer),
      'process_done', public.format_process_done(v_run.dried_plant_batch_id)
    ),
    auth.uid(), v_run.plant_batch_id, v_run.id, v_run.dried_plant_batch_id
  FROM public.storage_places AS place WHERE place.id = p_dryer_id;

  RETURN QUERY SELECT v_run.dried_plant_batch_id, v_run.plant_batch_id, v_run.dryer_id,
                      v_run.started_at, v_ended_at, v_run.run_number;
END;
$function$;

-- ---------------------------------------------------------------------------
-- Unload to silo
-- ---------------------------------------------------------------------------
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
BEGIN
  SELECT batch.* INTO v_batch
  FROM public.dried_plant_batches AS batch
  WHERE batch.id = p_dried_batch_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Dried plant batch not found';
  END IF;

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

CREATE OR REPLACE FUNCTION public.complete_unload_batch(p_active_batch_id uuid)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_active_batch record;
  v_batch public.dried_plant_batches;
  v_dryer_id uuid;
  v_unload_quantity numeric(12,3);
  v_total_allocated numeric(12,3) := 0;
  v_new_unloaded numeric(12,3);
  v_new_remaining numeric(12,3);
  v_allocation record;
  v_target_silo record;
  v_source_issue_id uuid;
  v_plant_batch_id uuid;
  v_batch_process text;
  v_batch_variety text;
  v_event_at timestamptz := now();
BEGIN
  SELECT * INTO v_active_batch
  FROM public.active_unload_batches
  WHERE id = p_active_batch_id AND status = 'transfer_pending'
  FOR UPDATE;
  IF v_active_batch.id IS NULL THEN
    RAISE EXCEPTION 'Active unload batch not found or already completed';
  END IF;

  SELECT batch.* INTO v_batch
  FROM public.dried_plant_batches AS batch
  WHERE batch.id = v_active_batch.dried_plant_batch_id
  FOR UPDATE;

  v_dryer_id := v_active_batch.dryer_id;
  v_unload_quantity := v_active_batch.unload_quantity;

  SELECT COALESCE(SUM(quantity), 0) INTO v_total_allocated
  FROM public.active_unload_destinations
  WHERE active_unload_batch_id = p_active_batch_id;
  IF ABS(v_total_allocated - v_unload_quantity) > 0.0001 THEN
    RAISE EXCEPTION 'Allocation total (%) does not match unload quantity (%)', v_total_allocated, v_unload_quantity;
  END IF;

  v_new_unloaded := COALESCE(v_batch.unloaded_quantity, 0) + v_total_allocated;
  IF v_new_unloaded > COALESCE(v_batch.total_quantity, 0) + 0.0001 THEN
    RAISE EXCEPTION 'Cannot unload more than the batch holds';
  END IF;
  v_new_remaining := GREATEST(0, COALESCE(v_batch.total_quantity, 0) - v_new_unloaded);

  SELECT source.plant_batch_id INTO v_plant_batch_id
  FROM public.dried_plant_batch_sources AS source
  WHERE source.dried_plant_batch_id = v_batch.id AND source.plant_batch_id IS NOT NULL
  ORDER BY source.created_at, source.id
  LIMIT 1;

  SELECT issue.id INTO v_source_issue_id
  FROM public.dried_plant_batch_sources AS source
  JOIN public.plant_batch_source_allocations AS allocation ON allocation.plant_batch_id = source.plant_batch_id
  JOIN public.paddy_issued_for_production AS issue ON issue.id = allocation.source_issue_id
  WHERE source.dried_plant_batch_id = v_batch.id
  ORDER BY allocation.created_at
  LIMIT 1;

  v_batch_process := NULLIF(trim(COALESCE(v_batch.process, '')), '');
  v_batch_variety := NULLIF(trim(COALESCE(v_batch.variety, '')), '');
  IF v_batch_process IS NULL OR v_batch_variety IS NULL OR v_source_issue_id IS NULL THEN
    SELECT COALESCE(v_source_issue_id, de.paddy_issued_for_production_id),
           COALESCE(v_batch_process, NULLIF(trim(de.process), '')),
           COALESCE(v_batch_variety, NULLIF(trim(de.variety), ''))
    INTO v_source_issue_id, v_batch_process, v_batch_variety
    FROM public.dried_plant_batch_sources dpbs
    JOIN public.drying_events de ON de.plant_batch_id = dpbs.plant_batch_id
    WHERE dpbs.dried_plant_batch_id = v_batch.id
    ORDER BY (de.paddy_issued_for_production_id IS NULL), de.created_at
    LIMIT 1;
  END IF;

  FOR v_allocation IN
    SELECT aud.id, aud.target_silo_id, aud.quantity, aud.lot_number
    FROM public.active_unload_destinations aud
    WHERE aud.active_unload_batch_id = p_active_batch_id
    ORDER BY aud.created_at, aud.id
  LOOP
    UPDATE public.storage_places
    SET quantity = COALESCE(quantity, 0) + v_allocation.quantity,
        activity_status = 'holding',
        loaded_at = v_event_at,
        loading_qty_qtl = GREATEST(0, COALESCE(loading_qty_qtl, 0) - v_allocation.quantity),
        loading_process = COALESCE(v_batch_process, loading_process),
        loading_variety = COALESCE(v_batch_variety, loading_variety),
        drying_status = 'holding'
    WHERE id = v_allocation.target_silo_id
    RETURNING * INTO v_target_silo;

    IF v_target_silo.type = 'godown_silos' THEN
      INSERT INTO public.godown_lot_inventory (godown_id, lot_number, quantity_qtl)
      VALUES (v_allocation.target_silo_id, COALESCE(v_allocation.lot_number, '—'), v_allocation.quantity)
      ON CONFLICT (godown_id, lot_number) DO UPDATE
      SET quantity_qtl = godown_lot_inventory.quantity_qtl + EXCLUDED.quantity_qtl,
          updated_at = v_event_at;
    END IF;

    -- Movement record the Silos and Plant screens read: dried paddy arrived in this silo.
    INSERT INTO public.drying_events (
      dryer_id, paddy_silo_id, unload_silo_id, qty, status, created_at, unloaded_at,
      paddy_issued_for_production_id, process, variety, plant_batch_id, dried_plant_batch_id
    ) VALUES (
      v_dryer_id, NULL, v_allocation.target_silo_id, v_allocation.quantity, 'unloaded',
      v_event_at, v_event_at, v_source_issue_id, v_batch_process, v_batch_variety,
      v_plant_batch_id, v_batch.id
    );
  END LOOP;

  UPDATE public.dried_plant_batches
  SET unloaded_quantity = v_new_unloaded,
      remaining_quantity = v_new_remaining,
      status = CASE WHEN v_new_remaining <= 0 THEN 'completed' ELSE 'active' END,
      transfer_pending_at = NULL,
      transfer_completed_at = v_event_at,
      completed_at = CASE WHEN v_new_remaining <= 0 THEN v_event_at ELSE completed_at END,
      updated_at = v_event_at
  WHERE id = v_batch.id;

  PERFORM public.reconcile_dryer_storage_quantity(v_dryer_id);

  UPDATE public.storage_places AS place
  SET activity_status = 'holding',
      drying_status = 'holding',
      unloading_qty = GREATEST(0, COALESCE(place.unloading_qty, 0) - v_total_allocated),
      loading_process = CASE WHEN COALESCE(place.quantity, 0) <= 0 THEN NULL ELSE place.loading_process END,
      loading_variety = CASE WHEN COALESCE(place.quantity, 0) <= 0 THEN NULL ELSE place.loading_variety END
  WHERE place.id = v_dryer_id;

  UPDATE public.active_unload_batches
  SET status = 'completed', completed_at = v_event_at, updated_at = v_event_at
  WHERE id = p_active_batch_id;

  RETURN true;
END;
$function$;

-- Undo an unload that was started by mistake, before the transfer was completed.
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
    SELECT target_silo_id, quantity
    FROM public.active_unload_destinations
    WHERE active_unload_batch_id = p_active_batch_id
  LOOP
    UPDATE public.storage_places
    SET loading_qty_qtl = GREATEST(0, COALESCE(loading_qty_qtl, 0) - v_destination.quantity),
        activity_status = CASE
          WHEN GREATEST(0, COALESCE(loading_qty_qtl, 0) - v_destination.quantity) <= 0 THEN 'holding'
          ELSE activity_status END
    WHERE id = v_destination.target_silo_id;
    PERFORM public.release_storage_location_lock(v_destination.target_silo_id, 'dryer_unload', p_active_batch_id::text);
  END LOOP;
  PERFORM public.release_storage_location_lock(v_active_batch.dryer_id, 'dryer_unload', p_active_batch_id::text);

  UPDATE public.storage_places
  SET unloading_qty = GREATEST(0, COALESCE(unloading_qty, 0) - v_active_batch.unload_quantity),
      activity_status = 'holding',
      drying_status = 'holding'
  WHERE id = v_active_batch.dryer_id;

  UPDATE public.dried_plant_batches
  SET transfer_pending_at = NULL, updated_at = now()
  WHERE id = v_active_batch.dried_plant_batch_id;

  DELETE FROM public.active_unload_destinations WHERE active_unload_batch_id = p_active_batch_id;
  DELETE FROM public.active_unload_batches WHERE id = p_active_batch_id;
  RETURN true;
END;
$function$;

REVOKE ALL ON FUNCTION public.cancel_unload_batch(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.cancel_unload_batch(uuid) TO authenticated, service_role;

-- When an unload finishes, the destination silo takes the batch's process, variety and times.
CREATE OR REPLACE FUNCTION public.sync_completed_dryer_unload_metadata()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_process text;
  v_variety text;
BEGIN
  IF NEW.status <> 'completed' OR OLD.status IS NOT DISTINCT FROM NEW.status THEN
    RETURN NEW;
  END IF;

  SELECT NULLIF(trim(batch.process), ''), NULLIF(trim(batch.variety), '')
  INTO v_process, v_variety
  FROM public.dried_plant_batches AS batch
  WHERE batch.id = NEW.dried_plant_batch_id;

  IF v_process IS NULL OR v_variety IS NULL THEN
    SELECT COALESCE(v_process, MIN(NULLIF(trim(de.process), ''))),
           COALESCE(v_variety, MIN(NULLIF(trim(de.variety), '')))
    INTO v_process, v_variety
    FROM public.dried_plant_batch_sources AS source
    JOIN public.drying_events AS de ON de.plant_batch_id = source.plant_batch_id
    WHERE source.dried_plant_batch_id = NEW.dried_plant_batch_id;
  END IF;

  UPDATE public.storage_places
  SET loading_process = COALESCE(v_process, loading_process),
      loading_variety = COALESCE(v_variety, loading_variety)
  WHERE id IN (
    SELECT target_silo_id FROM public.active_unload_destinations
    WHERE active_unload_batch_id = NEW.id
  );
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.write_completed_dryer_transfer_activity_events()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_event_at timestamptz := COALESCE(NEW.completed_at, now());
  v_batch public.dried_plant_batches;
  v_process text;
  v_variety text;
  v_process_done text;
BEGIN
  IF OLD.status IS DISTINCT FROM 'transfer_pending'
     OR NEW.status IS DISTINCT FROM 'completed' THEN
    RETURN NEW;
  END IF;

  SELECT batch.* INTO v_batch
  FROM public.dried_plant_batches AS batch WHERE batch.id = NEW.dried_plant_batch_id;
  v_process := NULLIF(trim(COALESCE(v_batch.process, '')), '');
  v_variety := NULLIF(trim(COALESCE(v_batch.variety, '')), '');

  IF v_process IS NULL OR v_variety IS NULL THEN
    SELECT COALESCE(v_process, MIN(NULLIF(trim(event.process), ''))),
           COALESCE(v_variety, MIN(NULLIF(trim(event.variety), '')))
    INTO v_process, v_variety
    FROM public.dried_plant_batch_sources AS source
    JOIN public.drying_events AS event ON event.plant_batch_id = source.plant_batch_id
    WHERE source.dried_plant_batch_id = NEW.dried_plant_batch_id;
  END IF;

  v_process_done := public.format_process_done(NEW.dried_plant_batch_id);

  INSERT INTO public.storage_activity_events (
    physical_place_id, event_type, workflow_type, workflow_id, quantity, unit,
    source_place_id, destination_place_id, event_at, metadata, created_by, output_batch_id
  )
  SELECT
    destination.target_silo_id, 'loaded', 'dryer_unload', NEW.id::uuid,
    destination.quantity, 'qtl', NEW.dryer_id, destination.target_silo_id,
    v_event_at,
    jsonb_build_object(
      'process', v_process,
      'variety', v_variety,
      'process_done', v_process_done,
      'lot_number', destination.lot_number,
      'batch_number', v_batch.batch_number,
      'dried_plant_batch_id', NEW.dried_plant_batch_id
    ),
    auth.uid(), NEW.dried_plant_batch_id
  FROM public.active_unload_destinations AS destination
  WHERE destination.active_unload_batch_id = NEW.id
    AND destination.quantity > 0;

  INSERT INTO public.storage_activity_events (
    physical_place_id, event_type, workflow_type, workflow_id, quantity, unit,
    source_place_id, event_at, metadata, created_by, output_batch_id
  ) VALUES (
    NEW.dryer_id, 'unloaded', 'dryer_unload', NEW.id::uuid, NEW.unload_quantity, 'qtl',
    NEW.dryer_id, v_event_at,
    jsonb_build_object('process', v_process, 'variety', v_variety, 'process_done', v_process_done,
      'batch_number', v_batch.batch_number, 'dried_plant_batch_id', NEW.dried_plant_batch_id),
    auth.uid(), NEW.dried_plant_batch_id
  );

  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION public.resolve_source_batch_metadata(uuid, uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.batch_process_seconds(uuid, integer) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.format_process_done(uuid, text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.sync_plant_batch_metadata() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.resolve_source_batch_metadata(uuid, uuid) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.batch_process_seconds(uuid, integer) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.format_process_done(uuid, text) TO authenticated, service_role;

-- ===== plant/02_start_dryer_order.sql
-- The run row must exist before its sources point at it.
CREATE OR REPLACE FUNCTION public.start_dryer_load(p_dryer_id uuid, p_target_duration_seconds integer DEFAULT NULL::integer)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_run_id uuid;
  v_event_at timestamptz := now();
  v_holding_ids uuid[];
  v_holding_quantity numeric := 0;
  v_batch public.dried_plant_batches;
  v_batch_id uuid;
  v_batch_number integer;
  v_run_number integer;
  v_plant_batch_id uuid;
  v_process text;
  v_variety text;
BEGIN
  SELECT run.id INTO v_run_id
  FROM public.dryer_runs AS run
  WHERE run.dryer_id = p_dryer_id AND run.ended_at IS NULL
  ORDER BY run.started_at DESC
  LIMIT 1
  FOR UPDATE;
  IF v_run_id IS NOT NULL THEN
    RETURN v_run_id;
  END IF;

  PERFORM 1 FROM public.storage_places WHERE id = p_dryer_id AND type = 'dryer' FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Dryer not found';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.active_unload_batches AS unload
    WHERE unload.dryer_id = p_dryer_id AND unload.status = 'transfer_pending'
  ) THEN
    RAISE EXCEPTION 'Complete the pending unload from this Dryer before starting it';
  END IF;

  PERFORM 1
  FROM public.dryer_holding_entries AS holding
  WHERE holding.dryer_id = p_dryer_id AND holding.status = 'open'
  FOR UPDATE;

  SELECT array_agg(holding.id ORDER BY holding.transferred_at, holding.entered_at, holding.id),
         COALESCE(SUM(holding.quantity), 0)
  INTO v_holding_ids, v_holding_quantity
  FROM public.dryer_holding_entries AS holding
  WHERE holding.dryer_id = p_dryer_id
    AND holding.status = 'open'
    AND holding.transferred_at IS NOT NULL;

  -- What is already in the dryer from an earlier run and not yet unloaded.
  SELECT batch.* INTO v_batch
  FROM public.dried_plant_batches AS batch
  WHERE batch.dryer_id = p_dryer_id
    AND COALESCE(batch.remaining_quantity, batch.total_quantity - COALESCE(batch.unloaded_quantity, 0)) > 0
  ORDER BY batch.started_at DESC, batch.created_at DESC
  LIMIT 1
  FOR UPDATE;
  v_batch_id := v_batch.id;

  IF v_batch_id IS NULL AND COALESCE(v_holding_quantity, 0) <= 0 THEN
    IF EXISTS (
      SELECT 1 FROM public.dryer_holding_entries AS holding
      WHERE holding.dryer_id = p_dryer_id AND holding.status = 'open'
    ) THEN
      RAISE EXCEPTION 'Complete the transfer to this Dryer before starting it';
    END IF;
    RAISE EXCEPTION 'This Dryer is empty. Issue paddy to it and complete the transfer first';
  END IF;

  -- Close the holdings first so the dryer quantity is not counted twice.
  IF COALESCE(v_holding_quantity, 0) > 0 THEN
    UPDATE public.dryer_holding_entries
    SET status = 'closed', closed_at = v_event_at
    WHERE id = ANY(v_holding_ids);
  END IF;

  IF v_batch_id IS NULL THEN
    v_batch_number := nextval('public.dried_plant_batch_seq');
    INSERT INTO public.dried_plant_batches(
      dryer_id, batch_number, total_quantity, unloaded_quantity, status,
      started_at, lifecycle_version
    ) VALUES (
      p_dryer_id, v_batch_number, v_holding_quantity, 0, 'active', v_event_at, 'clean_v1'
    )
    RETURNING id INTO v_batch_id;
  ELSE
    v_batch_number := v_batch.batch_number;
    IF COALESCE(v_holding_quantity, 0) > 0 THEN
      UPDATE public.dried_plant_batches
      SET total_quantity = total_quantity + v_holding_quantity,
          status = 'active', completed_at = NULL, updated_at = v_event_at
      WHERE id = v_batch_id;
    END IF;
  END IF;

  v_run_id := gen_random_uuid();

  -- The run is filed under the first plant batch that went into this dried batch.
  SELECT source.plant_batch_id INTO v_plant_batch_id
  FROM public.dried_plant_batch_sources AS source
  WHERE source.dried_plant_batch_id = v_batch_id AND source.plant_batch_id IS NOT NULL
  ORDER BY source.created_at, source.id
  LIMIT 1;
  IF v_plant_batch_id IS NULL THEN
    SELECT holding.plant_batch_id INTO v_plant_batch_id
    FROM public.dryer_holding_entries AS holding
    WHERE holding.id = ANY(COALESCE(v_holding_ids, ARRAY[]::uuid[]))
    ORDER BY holding.transferred_at, holding.entered_at, holding.id
    LIMIT 1;
  END IF;

  SELECT COALESCE(MAX(run.run_number), 0) + 1 INTO v_run_number
  FROM public.dryer_runs AS run
  WHERE run.dried_plant_batch_id = v_batch_id;

  INSERT INTO public.dryer_runs(
    id, dryer_id, plant_batch_id, dried_plant_batch_id, started_at, run_number, batch_number,
    target_duration_seconds, lifecycle_version
  ) VALUES (
    v_run_id, p_dryer_id, v_plant_batch_id, v_batch_id, v_event_at, v_run_number, v_batch_number,
    NULLIF(p_target_duration_seconds, 0), 'clean_v1'
  );

  IF COALESCE(v_holding_quantity, 0) > 0 THEN
    INSERT INTO public.dried_plant_batch_sources(
      dried_plant_batch_id, dryer_run_id, plant_batch_id, source_quantity
    )
    SELECT v_batch_id, v_run_id, holding.plant_batch_id, holding.quantity
    FROM public.dryer_holding_entries AS holding
    WHERE holding.id = ANY(v_holding_ids);
  END IF;

  SELECT string_agg(DISTINCT NULLIF(trim(pb.process), ''), ', '),
         string_agg(DISTINCT NULLIF(trim(pb.variety), ''), ', ')
  INTO v_process, v_variety
  FROM public.dried_plant_batch_sources AS source
  JOIN public.plant_batches AS pb ON pb.id = source.plant_batch_id
  WHERE source.dried_plant_batch_id = v_batch_id;

  UPDATE public.dried_plant_batches
  SET dryer_run_id = COALESCE(dryer_run_id, v_run_id),
      source_load_id = COALESCE(source_load_id, v_run_id),
      process = COALESCE(v_process, process),
      variety = COALESCE(v_variety, variety),
      updated_at = v_event_at
  WHERE id = v_batch_id;

  UPDATE public.analysis_records AS analysis
  SET processing_load_id = v_run_id
  WHERE analysis.plant_batch_id IN (
      SELECT holding.plant_batch_id FROM public.dryer_holding_entries AS holding
      WHERE holding.id = ANY(COALESCE(v_holding_ids, ARRAY[]::uuid[]))
    )
    AND analysis.processing_load_id IS NULL
    AND analysis.analysis_scope <> 'combined';

  PERFORM public.reconcile_dryer_storage_quantity(p_dryer_id);

  UPDATE public.storage_places
  SET activity_status = 'drying',
      dryer_operating_status = 'running',
      drying_status = 'holding',
      drying_started_at = v_event_at,
      drying_completed_at = NULL,
      loading_process = COALESCE(v_process, loading_process),
      loading_variety = COALESCE(v_variety, loading_variety)
  WHERE id = p_dryer_id;

  INSERT INTO public.storage_activity_events(
    physical_place_id, event_type, workflow_type, workflow_id, quantity, unit,
    destination_place_id, event_at, metadata, created_by, plant_batch_id, processing_load_id, output_batch_id
  )
  SELECT p_dryer_id, 'drying_started', 'drying', v_run_id, place.quantity, 'qtl',
    p_dryer_id, v_event_at,
    jsonb_build_object('process', v_process, 'variety', v_variety,
      'dried_plant_batch_id', v_batch_id, 'batch_number', v_batch_number, 'run_number', v_run_number),
    auth.uid(), v_plant_batch_id, v_run_id, v_batch_id
  FROM public.storage_places AS place WHERE place.id = p_dryer_id;

  RETURN v_run_id;
END;
$function$;


-- ===== plant/03_cooker_lifecycle.sql
-- Plant: cooker lifecycle (issue -> transfer -> start/off -> unload to silo) made consistent
-- with the dryer, and every silo load now records which batch arrived and what was done to it.

ALTER TABLE public.drying_events
  ADD COLUMN IF NOT EXISTS cooked_plant_batch_id uuid REFERENCES public.cooked_plant_batches(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS process_done text;
CREATE INDEX IF NOT EXISTS drying_events_cooked_plant_batch_id_idx ON public.drying_events (cooked_plant_batch_id);
ALTER TABLE public.cooker_holding_entries
  ADD COLUMN IF NOT EXISTS transferred_at timestamptz;

-- Each "arrived in a silo" record names its batch and what has been done to it so far.
CREATE OR REPLACE FUNCTION public.stamp_unload_ledger()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_number integer;
  v_done text;
  v_process text;
  v_variety text;
BEGIN
  IF NEW.status <> 'unloaded' OR NEW.unload_silo_id IS NULL THEN
    RETURN NEW;
  END IF;

  IF NEW.cooked_plant_batch_id IS NOT NULL THEN
    SELECT COALESCE(cooker_batch.batch_number, cooked.batch_number),
           COALESCE(cooked.process_done, operation.process_done),
           NULLIF(trim(cooked.process), ''),
           NULLIF(NULLIF(NULLIF(trim(cooked.variety), ''), 'Unknown'), 'Mixed')
    INTO v_number, v_done, v_process, v_variety
    FROM public.cooked_plant_batches AS cooked
    LEFT JOIN public.cooker_operations AS operation ON operation.id = cooked.cooker_operation_id
    LEFT JOIN public.cooker_plant_batches AS cooker_batch ON cooker_batch.cooker_operation_id = cooked.cooker_operation_id
    WHERE cooked.id = NEW.cooked_plant_batch_id;
    NEW.issued_group_key := COALESCE(NULLIF(trim(NEW.issued_group_key), ''), 'Cooking Batch ' || COALESCE(v_number::text, '—'));
    NEW.process_done := COALESCE(NULLIF(trim(NEW.process_done), ''), public.format_process_done(NEW.cooked_plant_batch_id, v_done));
  ELSIF NEW.dried_plant_batch_id IS NOT NULL THEN
    SELECT batch.batch_number, NULLIF(trim(batch.process), ''), NULLIF(trim(batch.variety), '')
    INTO v_number, v_process, v_variety
    FROM public.dried_plant_batches AS batch
    WHERE batch.id = NEW.dried_plant_batch_id;
    NEW.issued_group_key := COALESCE(NULLIF(trim(NEW.issued_group_key), ''), 'Drying Batch ' || COALESCE(v_number::text, '—'));
    NEW.process_done := COALESCE(NULLIF(trim(NEW.process_done), ''), public.format_process_done(NEW.dried_plant_batch_id));
  END IF;

  NEW.process := COALESCE(NULLIF(trim(NEW.process), ''), v_process);
  NEW.variety := COALESCE(NULLIF(trim(NEW.variety), ''), v_variety);
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS trg_z_stamp_unload_ledger ON public.drying_events;
CREATE TRIGGER trg_z_stamp_unload_ledger
BEFORE INSERT ON public.drying_events
FOR EACH ROW EXECUTE FUNCTION public.stamp_unload_ledger();
REVOKE ALL ON FUNCTION public.stamp_unload_ledger() FROM PUBLIC, anon, authenticated;

-- These two helpers belong to the older "issue creates the operation" path only.
CREATE OR REPLACE FUNCTION public.sync_cooker_issue_source_activity()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_operation public.cooker_operations;
BEGIN
  SELECT * INTO v_operation
  FROM public.cooker_operations
  WHERE id = NEW.cooker_operation_id;
  IF v_operation.status <> 'issued' OR v_operation.transfer_completed_at IS NOT NULL THEN
    RETURN NEW;
  END IF;
  UPDATE public.storage_places
  SET activity_status = 'unloading'
  WHERE id = NEW.source_paddy_silo_id;
  INSERT INTO public.storage_activity_events (
    physical_place_id, event_type, workflow_type, workflow_id,
    quantity, unit, source_place_id, destination_place_id, event_at,
    metadata, created_by
  ) VALUES (
    NEW.source_paddy_silo_id, 'unloading_started', 'cooker_load', NEW.cooker_operation_id,
    NEW.quantity, 'qtl', NEW.source_paddy_silo_id, v_operation.cooker_id, v_operation.issued_at,
    jsonb_build_object('process', v_operation.process, 'variety', v_operation.source_variety), auth.uid()
  );
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.sync_cooker_allocation_lineage()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
BEGIN
  IF EXISTS (
    SELECT 1 FROM public.cooker_operations AS operation
    WHERE operation.id = NEW.cooker_operation_id AND operation.lifecycle_version = 'clean_v1'
  ) THEN
    RETURN NEW;
  END IF;
  UPDATE public.cooker_operations
  SET plant_batch_id = NEW.plant_batch_id,
      paddy_batch_id = NULL,
      updated_at = now()
  WHERE id = NEW.cooker_operation_id
    AND plant_batch_id IS DISTINCT FROM NEW.plant_batch_id;
  INSERT INTO public.cooker_plant_batches(
    cooker_operation_id, batch_number, total_quantity, remaining_quantity,
    process, process_done, variety, status
  )
  SELECT
    operation.id,
    batch.plant_batch_number,
    operation.quantity,
    operation.quantity,
    COALESCE(operation.source_process, operation.process),
    COALESCE(operation.process_done, 'steam'),
    COALESCE(operation.source_variety, '—'),
    CASE WHEN operation.status IN ('issued', 'cooking', 'completed', 'unloading')
      THEN operation.status ELSE 'issued' END
  FROM public.cooker_operations operation
  JOIN public.plant_batches batch ON batch.id = NEW.plant_batch_id
  WHERE operation.id = NEW.cooker_operation_id
  ON CONFLICT (cooker_operation_id) DO UPDATE
  SET batch_number = EXCLUDED.batch_number,
      updated_at = now();
  RETURN NEW;
END;
$function$;

-- ---------------------------------------------------------------------------
-- Transfer complete: silo -> cooker
-- ---------------------------------------------------------------------------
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
BEGIN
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
  WHERE id = v_holding.cooker_id AND type = 'cooker'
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
      AND place.type IN ('paddy_silo', 'mill_paddy_silo')
    FOR UPDATE;
    IF NOT FOUND OR COALESCE(v_source_quantity, 0) < v_allocation.quantity THEN
      RAISE EXCEPTION 'Source silo does not have enough quantity';
    END IF;
    UPDATE public.storage_places
    SET quantity = COALESCE(quantity, 0) - v_allocation.quantity,
        activity_status = 'holding'
    WHERE id = v_allocation.source_silo_id;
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
      v_allocation.quantity, 'qtl', v_allocation.source_silo_id, v_holding.cooker_id, v_event_at,
      jsonb_build_object('plant_batch_id', v_holding.plant_batch_id, 'holding_entry_id', v_holding.id,
        'process', v_plant_batch.process, 'variety', v_plant_batch.variety, 'lifecycle_version', 'clean_v1'),
      auth.uid(), v_holding.plant_batch_id
    ),
    (
      v_holding.cooker_id, 'loaded', 'cooker_load', v_holding.id,
      v_allocation.quantity, 'qtl', v_allocation.source_silo_id, v_holding.cooker_id, v_event_at,
      jsonb_build_object('plant_batch_id', v_holding.plant_batch_id, 'holding_entry_id', v_holding.id,
        'process', v_plant_batch.process, 'variety', v_plant_batch.variety, 'lifecycle_version', 'clean_v1'),
      auth.uid(), v_holding.plant_batch_id
    );
  END LOOP;

  IF v_total_quantity <= 0 OR v_total_quantity <> v_holding.quantity THEN
    RAISE EXCEPTION 'Holding quantity does not match source allocations';
  END IF;

  UPDATE public.cooker_holding_entries
  SET transferred_at = v_event_at
  WHERE id = v_holding.id;

  UPDATE public.storage_places
  SET quantity = COALESCE(quantity, 0) + v_total_quantity,
      activity_status = CASE WHEN activity_status = 'cooking' THEN activity_status ELSE 'holding' END,
      loaded_at = v_event_at,
      loading_process = COALESCE(NULLIF(trim(v_plant_batch.process), ''), loading_process),
      loading_variety = COALESCE(NULLIF(trim(v_plant_batch.variety), ''), loading_variety)
  WHERE id = v_holding.cooker_id;

  RETURN true;
END;
$function$;

-- The holding stays open after the transfer: starting the cooker is what closes it.
CREATE OR REPLACE FUNCTION public.complete_clean_cooker_transfer(p_holding_entry_id uuid)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
BEGIN
  PERFORM public.complete_clean_cooker_transfer_base(p_holding_entry_id);
  RETURN true;
END;
$function$;

-- ---------------------------------------------------------------------------
-- Start / off
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.start_cooking_load(p_cooker_id uuid, p_process_done text DEFAULT 'steam'::text, p_target_duration_seconds integer DEFAULT NULL::integer)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_operation public.cooker_operations;
  v_operation_id uuid;
  v_event_at timestamptz := now();
  v_holding_ids uuid[];
  v_holding_quantity numeric := 0;
  v_first_plant_batch uuid;
  v_first_silo uuid;
  v_process text;
  v_variety text;
  v_batch_number integer;
  v_run_number integer;
BEGIN
  IF p_process_done NOT IN ('steam', 'boiled') THEN
    RAISE EXCEPTION 'Cooker Process Done must be steam or boiled';
  END IF;

  SELECT operation.id INTO v_operation_id
  FROM public.cooker_operations AS operation
  WHERE operation.cooker_id = p_cooker_id
    AND operation.status = 'cooking'
  ORDER BY operation.cooking_started_at DESC
  LIMIT 1
  FOR UPDATE;
  IF v_operation_id IS NOT NULL THEN
    RETURN v_operation_id;
  END IF;

  PERFORM 1 FROM public.storage_places WHERE id = p_cooker_id AND type = 'cooker' FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Cooker not found';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.cooker_unload_batches AS unload
    WHERE unload.cooker_id = p_cooker_id AND unload.status = 'transfer_pending'
  ) THEN
    RAISE EXCEPTION 'Complete the pending unload from this Cooker before starting it';
  END IF;

  PERFORM 1
  FROM public.cooker_holding_entries AS holding
  WHERE holding.cooker_id = p_cooker_id AND holding.status = 'open'
  FOR UPDATE;

  SELECT array_agg(holding.id ORDER BY holding.transferred_at, holding.entered_at, holding.id),
         COALESCE(SUM(holding.quantity), 0)
  INTO v_holding_ids, v_holding_quantity
  FROM public.cooker_holding_entries AS holding
  WHERE holding.cooker_id = p_cooker_id
    AND holding.status = 'open'
    AND holding.transferred_at IS NOT NULL;

  -- A load that was cooked before, switched off, and is still in the cooker.
  SELECT operation.* INTO v_operation
  FROM public.cooker_operations AS operation
  WHERE operation.cooker_id = p_cooker_id
    AND operation.status IN ('issued', 'completed')
    AND operation.transfer_completed_at IS NOT NULL
    AND COALESCE((
      SELECT cooked.remaining_quantity FROM public.cooked_plant_batches AS cooked
      WHERE cooked.cooker_operation_id = operation.id
      ORDER BY cooked.created_at DESC LIMIT 1
    ), operation.quantity) > 0
  ORDER BY operation.issued_at DESC
  LIMIT 1
  FOR UPDATE;
  v_operation_id := v_operation.id;

  IF v_operation_id IS NULL AND COALESCE(v_holding_quantity, 0) <= 0 THEN
    IF EXISTS (
      SELECT 1 FROM public.cooker_holding_entries AS holding
      WHERE holding.cooker_id = p_cooker_id AND holding.status = 'open'
    ) THEN
      RAISE EXCEPTION 'Complete the transfer to this Cooker before starting it';
    END IF;
    RAISE EXCEPTION 'This Cooker is empty. Issue paddy to it and complete the transfer first';
  END IF;

  IF COALESCE(v_holding_quantity, 0) > 0 THEN
    UPDATE public.cooker_holding_entries
    SET status = 'closed', closed_at = v_event_at
    WHERE id = ANY(v_holding_ids);

    SELECT holding.plant_batch_id INTO v_first_plant_batch
    FROM public.cooker_holding_entries AS holding
    WHERE holding.id = ANY(v_holding_ids)
    ORDER BY holding.transferred_at, holding.entered_at, holding.id
    LIMIT 1;

    SELECT allocation.source_silo_id INTO v_first_silo
    FROM public.plant_batch_source_allocations AS allocation
    WHERE allocation.plant_batch_id = v_first_plant_batch
    ORDER BY allocation.created_at, allocation.id
    LIMIT 1;

    SELECT string_agg(DISTINCT NULLIF(trim(pb.process), ''), ', '),
           string_agg(DISTINCT NULLIF(trim(pb.variety), ''), ', ')
    INTO v_process, v_variety
    FROM public.cooker_holding_entries AS holding
    JOIN public.plant_batches AS pb ON pb.id = holding.plant_batch_id
    WHERE holding.id = ANY(v_holding_ids);
  END IF;

  IF v_operation_id IS NULL THEN
    v_operation_id := gen_random_uuid();
    v_batch_number := nextval('public.cooker_plant_batch_seq');
    INSERT INTO public.cooker_operations(
      id, cooker_id, source_paddy_silo_id, plant_batch_id, quantity, process, process_done,
      source_process, source_variety, status, issued_at, transfer_completed_at, cooking_started_at,
      batch_number, target_duration_seconds, lifecycle_version
    ) VALUES (
      v_operation_id, p_cooker_id, v_first_silo, v_first_plant_batch, v_holding_quantity,
      COALESCE(v_process, 'raw rice'), p_process_done,
      COALESCE(v_process, 'raw rice'), COALESCE(v_variety, 'Mixed'), 'cooking', v_event_at, v_event_at, v_event_at,
      v_batch_number, NULLIF(p_target_duration_seconds, 0), 'clean_v1'
    );
    INSERT INTO public.cooker_plant_batches(
      cooker_operation_id, batch_number, total_quantity, remaining_quantity,
      process, process_done, variety, status
    ) VALUES (
      v_operation_id, v_batch_number, v_holding_quantity, v_holding_quantity,
      COALESCE(v_process, 'raw rice'), p_process_done, COALESCE(v_variety, 'Mixed'), 'cooking'
    );
  ELSE
    UPDATE public.cooker_operations
    SET quantity = quantity + COALESCE(v_holding_quantity, 0),
        status = 'cooking',
        process_done = p_process_done,
        cooking_started_at = COALESCE(cooking_started_at, v_event_at),
        cooking_completed_at = NULL,
        target_duration_seconds = NULLIF(p_target_duration_seconds, 0),
        updated_at = v_event_at
    WHERE id = v_operation_id;
    UPDATE public.cooker_plant_batches
    SET total_quantity = total_quantity + COALESCE(v_holding_quantity, 0),
        remaining_quantity = remaining_quantity + COALESCE(v_holding_quantity, 0),
        process_done = p_process_done,
        status = 'cooking',
        updated_at = v_event_at
    WHERE cooker_operation_id = v_operation_id;
    UPDATE public.cooked_plant_batches
    SET total_quantity = total_quantity + COALESCE(v_holding_quantity, 0),
        remaining_quantity = remaining_quantity + COALESCE(v_holding_quantity, 0),
        process_done = p_process_done,
        updated_at = v_event_at
    WHERE cooker_operation_id = v_operation_id AND status = 'active';
  END IF;

  IF COALESCE(v_holding_quantity, 0) > 0 THEN
    INSERT INTO public.cooker_operation_sources(
      cooker_operation_id, source_paddy_silo_id, plant_batch_id, quantity
    )
    SELECT v_operation_id,
      (SELECT allocation.source_silo_id FROM public.plant_batch_source_allocations AS allocation
       WHERE allocation.plant_batch_id = holding.plant_batch_id
       ORDER BY allocation.created_at, allocation.id LIMIT 1),
      holding.plant_batch_id, holding.quantity
    FROM public.cooker_holding_entries AS holding
    WHERE holding.id = ANY(v_holding_ids);

    INSERT INTO public.cooked_plant_batch_sources(
      cooked_plant_batch_id, source_paddy_silo_id, plant_batch_id, quantity
    )
    SELECT cooked.id,
      (SELECT allocation.source_silo_id FROM public.plant_batch_source_allocations AS allocation
       WHERE allocation.plant_batch_id = holding.plant_batch_id
       ORDER BY allocation.created_at, allocation.id LIMIT 1),
      holding.plant_batch_id, holding.quantity
    FROM public.cooker_holding_entries AS holding
    JOIN public.cooked_plant_batches AS cooked
      ON cooked.cooker_operation_id = v_operation_id AND cooked.status = 'active'
    WHERE holding.id = ANY(v_holding_ids)
    ON CONFLICT DO NOTHING;

    UPDATE public.analysis_records AS analysis
    SET processing_load_id = v_operation_id
    WHERE analysis.plant_batch_id IN (
        SELECT holding.plant_batch_id FROM public.cooker_holding_entries AS holding
        WHERE holding.id = ANY(v_holding_ids)
      )
      AND analysis.processing_load_id IS NULL
      AND analysis.analysis_scope <> 'combined';
  END IF;

  SELECT COALESCE(MAX(run.run_number), 0) + 1 INTO v_run_number
  FROM public.cooker_runs AS run
  WHERE run.cooker_operation_id = v_operation_id;

  INSERT INTO public.cooker_runs(
    cooker_operation_id, run_number, started_at, process_done, target_duration_seconds
  ) VALUES (
    v_operation_id, v_run_number, v_event_at, p_process_done, NULLIF(p_target_duration_seconds, 0)
  );

  UPDATE public.storage_places
  SET activity_status = 'cooking',
      loading_process = COALESCE(v_process, loading_process),
      loading_variety = COALESCE(v_variety, loading_variety)
  WHERE id = p_cooker_id;

  INSERT INTO public.storage_activity_events(
    physical_place_id, event_type, workflow_type, workflow_id, quantity, unit,
    destination_place_id, event_at, metadata, created_by, processing_load_id
  )
  SELECT p_cooker_id, 'cooking_started', 'cooking', v_operation_id, operation.quantity, 'qtl',
    p_cooker_id, v_event_at,
    jsonb_build_object('process', operation.process, 'variety', operation.source_variety,
      'process_done', p_process_done, 'run_number', v_run_number),
    auth.uid(), v_operation_id
  FROM public.cooker_operations AS operation WHERE operation.id = v_operation_id;

  RETURN v_operation_id;
END;
$function$;

-- OFF COOKER: the load stays in the cooker, ready to be cooked again or unloaded.
CREATE OR REPLACE FUNCTION public.stop_cooking(p_cooker_operation_id uuid)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_operation public.cooker_operations;
  v_event_at timestamptz := now();
  v_seconds integer;
BEGIN
  SELECT * INTO v_operation FROM public.cooker_operations WHERE id = p_cooker_operation_id FOR UPDATE;
  IF NOT FOUND OR v_operation.status <> 'cooking' THEN RAISE EXCEPTION 'Cooker operation is not cooking'; END IF;

  UPDATE public.cooker_runs SET ended_at = v_event_at
  WHERE cooker_operation_id = p_cooker_operation_id AND ended_at IS NULL;

  SELECT COALESCE(SUM(EXTRACT(EPOCH FROM (run.ended_at - run.started_at))), 0)::integer INTO v_seconds
  FROM public.cooker_runs AS run
  WHERE run.cooker_operation_id = p_cooker_operation_id AND run.ended_at IS NOT NULL;

  UPDATE public.cooker_operations
  SET status = 'issued',
      cooking_completed_at = v_event_at,
      actual_duration_seconds = v_seconds,
      updated_at = v_event_at
  WHERE id = p_cooker_operation_id;
  UPDATE public.cooker_plant_batches
  SET status = 'completed', updated_at = v_event_at
  WHERE cooker_operation_id = p_cooker_operation_id;
  UPDATE public.storage_places SET activity_status = 'holding' WHERE id = v_operation.cooker_id;

  INSERT INTO public.storage_activity_events(
    physical_place_id, event_type, workflow_type, workflow_id, quantity, unit,
    source_place_id, destination_place_id, event_at, metadata, created_by, processing_load_id
  ) VALUES (
    v_operation.cooker_id, 'cooking_completed', 'cooking', p_cooker_operation_id,
    v_operation.quantity, 'qtl', v_operation.source_paddy_silo_id, v_operation.cooker_id, v_event_at,
    jsonb_build_object('process', v_operation.process, 'variety', v_operation.source_variety,
      'duration_seconds', v_seconds,
      'process_done', public.format_process_done(p_cooker_operation_id, v_operation.process_done)),
    auth.uid(), p_cooker_operation_id
  );
  RETURN true;
END;
$function$;

-- ---------------------------------------------------------------------------
-- Unload cooker -> silo
-- ---------------------------------------------------------------------------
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
BEGIN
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
    UPDATE public.storage_places
    SET quantity = COALESCE(quantity, 0) + v_dest.quantity,
        activity_status = 'holding',
        loading_qty_qtl = GREATEST(0, COALESCE(loading_qty_qtl, 0) - v_dest.quantity),
        loaded_at = v_event_at,
        loading_process = COALESCE(v_operation.process, loading_process),
        loading_variety = COALESCE(v_variety, loading_variety)
    WHERE id = v_dest.target_silo_id;

    INSERT INTO public.storage_activity_events(
      physical_place_id, event_type, workflow_type, workflow_id,
      quantity, unit, source_place_id, destination_place_id, event_at,
      metadata, created_by, processing_load_id, output_batch_id
    ) VALUES (
      v_dest.target_silo_id, 'loaded', 'cooker_unload', p_cooker_operation_id,
      v_dest.quantity, 'qtl', v_operation.cooker_id, v_dest.target_silo_id,
      v_event_at,
      jsonb_build_object(
        'process', v_operation.process,
        'variety', v_variety,
        'process_done', v_process_done,
        'cooked_plant_batch_id', v_unload.cooked_plant_batch_id
      ),
      auth.uid(), p_cooker_operation_id, v_unload.cooked_plant_batch_id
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
      activity_status = 'holding',
      unloading_qty = GREATEST(0, COALESCE(unloading_qty, 0) - v_total),
      loading_process = CASE WHEN COALESCE(quantity, 0) - v_total <= 0 THEN NULL ELSE loading_process END,
      loading_variety = CASE WHEN COALESCE(quantity, 0) - v_total <= 0 THEN NULL ELSE loading_variety END
  WHERE id = v_operation.cooker_id;

  -- Completing the unload releases the silos, then the arrivals are written to the movement record.
  UPDATE public.cooker_unload_batches
  SET status = 'completed', completed_at = v_event_at
  WHERE id = v_unload.id;

  INSERT INTO public.drying_events(
    unload_silo_id, qty, status, created_at, unloaded_at,
    process, variety, plant_batch_id, cooked_plant_batch_id
  )
  SELECT destination.target_silo_id, destination.quantity, 'unloaded', v_event_at, v_event_at,
    v_operation.process, v_variety, v_operation.plant_batch_id, v_unload.cooked_plant_batch_id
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

-- ===== plant/05_batch_history_before_cooking.sql
CREATE OR REPLACE FUNCTION public.batch_history_stages(p_batch_id uuid, p_depth integer DEFAULT 0)
RETURNS SETOF jsonb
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
  IF p_batch_id IS NULL OR p_depth > 8 THEN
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

    RETURN NEXT jsonb_build_object(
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

      RETURN NEXT jsonb_build_object(
        'stage_id', v_op.id,
        'kind', 'cook',
        'label', 'Cooking Batch ' || COALESCE(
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

  FOREACH v_source IN ARRAY v_sources
  LOOP
    CONTINUE WHEN v_source IS NULL OR v_source = p_batch_id;
    RETURN QUERY SELECT s FROM public.batch_history_stages(v_source, p_depth + 1) AS s;
  END LOOP;
END;
$function$;

-- ===== plant/06_cooker_unload_marks_cooker_unloaded.sql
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
BEGIN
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
    UPDATE public.storage_places
    SET quantity = COALESCE(quantity, 0) + v_dest.quantity,
        activity_status = 'holding',
        loading_qty_qtl = GREATEST(0, COALESCE(loading_qty_qtl, 0) - v_dest.quantity),
        loaded_at = v_event_at,
        loading_process = COALESCE(v_operation.process, loading_process),
        loading_variety = COALESCE(v_variety, loading_variety)
    WHERE id = v_dest.target_silo_id;

    INSERT INTO public.storage_activity_events(
      physical_place_id, event_type, workflow_type, workflow_id,
      quantity, unit, source_place_id, destination_place_id, event_at,
      metadata, created_by, processing_load_id, output_batch_id
    ) VALUES (
      v_dest.target_silo_id, 'loaded', 'cooker_unload', p_cooker_operation_id,
      v_dest.quantity, 'qtl', v_operation.cooker_id, v_dest.target_silo_id,
      v_event_at,
      jsonb_build_object(
        'process', v_operation.process,
        'variety', v_variety,
        'process_done', v_process_done,
        'cooked_plant_batch_id', v_unload.cooked_plant_batch_id
      ),
      auth.uid(), p_cooker_operation_id, v_unload.cooked_plant_batch_id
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
      activity_status = 'holding',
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
    v_total, 'qtl', v_operation.cooker_id, v_event_at,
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
    process, variety, plant_batch_id, cooked_plant_batch_id
  )
  SELECT destination.target_silo_id, destination.quantity, 'unloaded', v_event_at, v_event_at,
    v_operation.process, v_variety, v_operation.plant_batch_id, v_unload.cooked_plant_batch_id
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

-- ===== plant/07_transfer_loading_status.sql
-- A transfer shows as Loading / Unloading from Issue until Transfer Complete.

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
BEGIN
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

  PERFORM 1
  FROM public.storage_places
  WHERE id = p_equipment_id
    AND type = v_equipment_type
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Holding equipment not found';
  END IF;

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
      AND type IN ('paddy_silo', 'mill_paddy_silo')
    FOR UPDATE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Source silo not found';
    END IF;

    IF v_first_source_batch_id IS NULL THEN
      v_first_source_batch_id := v_source_batch_id;
      v_first_source_batch_type := v_source_batch_type;
      v_first_source_issue_id := v_source_issue_id;
      v_first_process := NULLIF(v_allocation->>'process', '');
    END IF;
    v_total_quantity := v_total_quantity + v_quantity;
  END LOOP;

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
      v_source.quantity, 'qtl', v_source.source_silo_id, p_equipment_id, v_event_at,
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
    v_total_quantity, 'qtl',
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
  v_order integer := 0;
BEGIN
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
    SELECT place.quantity INTO v_source_quantity
    FROM public.storage_places AS place
    WHERE place.id = v_allocation.source_silo_id
      AND place.type IN ('paddy_silo', 'mill_paddy_silo')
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
      v_allocation.quantity, 'qtl', v_allocation.source_silo_id, v_holding.dryer_id, v_event_at,
      jsonb_build_object('plant_batch_id', v_holding.plant_batch_id, 'holding_entry_id', v_holding.id,
        'process', v_plant_batch.process, 'variety', v_plant_batch.variety, 'lifecycle_version', 'clean_v1'),
      auth.uid(), v_holding.plant_batch_id
    ),
    (
      v_holding.dryer_id, 'loaded', 'issue_to_dryer', v_holding.id,
      v_allocation.quantity, 'qtl', v_allocation.source_silo_id, v_holding.dryer_id, v_event_at,
      jsonb_build_object('plant_batch_id', v_holding.plant_batch_id, 'holding_entry_id', v_holding.id,
        'process', v_plant_batch.process, 'variety', v_plant_batch.variety, 'lifecycle_version', 'clean_v1'),
      auth.uid(), v_holding.plant_batch_id
    );
  END LOOP;

  IF v_total_quantity <= 0 OR v_total_quantity <> v_holding.quantity THEN
    RAISE EXCEPTION 'Holding quantity does not match source allocations';
  END IF;

  UPDATE public.dryer_holding_entries
  SET transferred_at = v_event_at
  WHERE id = v_holding.id;

  UPDATE public.storage_places AS place
  SET quantity = COALESCE(place.quantity, 0) + v_total_quantity,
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
BEGIN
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
  WHERE id = v_holding.cooker_id AND type = 'cooker'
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
      AND place.type IN ('paddy_silo', 'mill_paddy_silo')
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
      v_allocation.quantity, 'qtl', v_allocation.source_silo_id, v_holding.cooker_id, v_event_at,
      jsonb_build_object('plant_batch_id', v_holding.plant_batch_id, 'holding_entry_id', v_holding.id,
        'process', v_plant_batch.process, 'variety', v_plant_batch.variety, 'lifecycle_version', 'clean_v1'),
      auth.uid(), v_holding.plant_batch_id
    ),
    (
      v_holding.cooker_id, 'loaded', 'cooker_load', v_holding.id,
      v_allocation.quantity, 'qtl', v_allocation.source_silo_id, v_holding.cooker_id, v_event_at,
      jsonb_build_object('plant_batch_id', v_holding.plant_batch_id, 'holding_entry_id', v_holding.id,
        'process', v_plant_batch.process, 'variety', v_plant_batch.variety, 'lifecycle_version', 'clean_v1'),
      auth.uid(), v_holding.plant_batch_id
    );
  END LOOP;

  IF v_total_quantity <= 0 OR v_total_quantity <> v_holding.quantity THEN
    RAISE EXCEPTION 'Holding quantity does not match source allocations';
  END IF;

  UPDATE public.cooker_holding_entries
  SET transferred_at = v_event_at
  WHERE id = v_holding.id;

  UPDATE public.storage_places
  SET quantity = COALESCE(quantity, 0) + v_total_quantity,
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

-- ===== plant/08_boiler.sql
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
BEGIN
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

  PERFORM 1
  FROM public.storage_places
  WHERE id = p_equipment_id
    AND (type = v_place_type OR (v_equipment_type = 'cooker' AND type IN ('cooker', 'boiler')))
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Holding equipment not found';
  END IF;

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
      AND type IN ('paddy_silo', 'mill_paddy_silo')
    FOR UPDATE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Source silo not found';
    END IF;

    IF v_first_source_batch_id IS NULL THEN
      v_first_source_batch_id := v_source_batch_id;
      v_first_source_batch_type := v_source_batch_type;
      v_first_source_issue_id := v_source_issue_id;
      v_first_process := NULLIF(v_allocation->>'process', '');
    END IF;
    v_total_quantity := v_total_quantity + v_quantity;
  END LOOP;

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
      v_source.quantity, 'qtl', v_source.source_silo_id, p_equipment_id, v_event_at,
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
    v_total_quantity, 'qtl',
    CASE WHEN array_length(v_source_ids, 1) = 1 THEN v_source_ids[1] ELSE NULL END,
    p_equipment_id, v_event_at,
    jsonb_strip_nulls(jsonb_build_object('plant_batch_id', v_plant_batch_id, 'holding_entry_id', v_holding_id,
      'process', v_process, 'variety', v_variety, 'lifecycle_version', 'clean_v1')),
    auth.uid(), v_plant_batch_id
  );

  RETURN v_plant_batch_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.start_cooking_load(p_cooker_id uuid, p_process_done text DEFAULT 'steam'::text, p_target_duration_seconds integer DEFAULT NULL::integer)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_operation public.cooker_operations;
  v_operation_id uuid;
  v_event_at timestamptz := now();
  v_holding_ids uuid[];
  v_holding_quantity numeric := 0;
  v_first_plant_batch uuid;
  v_first_silo uuid;
  v_process text;
  v_variety text;
  v_batch_number integer;
  v_run_number integer;
BEGIN
  -- Cookers only steam; boilers only boil.
  SELECT CASE WHEN type = 'boiler' THEN 'boiled' ELSE 'steam' END
  INTO p_process_done
  FROM public.storage_places
  WHERE id = p_cooker_id;
  IF p_process_done NOT IN ('steam', 'boiled') THEN
    RAISE EXCEPTION 'Cooker Process Done must be steam or boiled';
  END IF;

  SELECT operation.id INTO v_operation_id
  FROM public.cooker_operations AS operation
  WHERE operation.cooker_id = p_cooker_id
    AND operation.status = 'cooking'
  ORDER BY operation.cooking_started_at DESC
  LIMIT 1
  FOR UPDATE;
  IF v_operation_id IS NOT NULL THEN
    RETURN v_operation_id;
  END IF;

  PERFORM 1 FROM public.storage_places WHERE id = p_cooker_id AND type IN ('cooker', 'boiler') FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Cooker not found';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.cooker_unload_batches AS unload
    WHERE unload.cooker_id = p_cooker_id AND unload.status = 'transfer_pending'
  ) THEN
    RAISE EXCEPTION 'Complete the pending unload from this Cooker before starting it';
  END IF;

  PERFORM 1
  FROM public.cooker_holding_entries AS holding
  WHERE holding.cooker_id = p_cooker_id AND holding.status = 'open'
  FOR UPDATE;

  SELECT array_agg(holding.id ORDER BY holding.transferred_at, holding.entered_at, holding.id),
         COALESCE(SUM(holding.quantity), 0)
  INTO v_holding_ids, v_holding_quantity
  FROM public.cooker_holding_entries AS holding
  WHERE holding.cooker_id = p_cooker_id
    AND holding.status = 'open'
    AND holding.transferred_at IS NOT NULL;

  -- A load that was cooked before, switched off, and is still in the cooker.
  SELECT operation.* INTO v_operation
  FROM public.cooker_operations AS operation
  WHERE operation.cooker_id = p_cooker_id
    AND operation.status IN ('issued', 'completed')
    AND operation.transfer_completed_at IS NOT NULL
    AND COALESCE((
      SELECT cooked.remaining_quantity FROM public.cooked_plant_batches AS cooked
      WHERE cooked.cooker_operation_id = operation.id
      ORDER BY cooked.created_at DESC LIMIT 1
    ), operation.quantity) > 0
  ORDER BY operation.issued_at DESC
  LIMIT 1
  FOR UPDATE;
  v_operation_id := v_operation.id;

  IF v_operation_id IS NULL AND COALESCE(v_holding_quantity, 0) <= 0 THEN
    IF EXISTS (
      SELECT 1 FROM public.cooker_holding_entries AS holding
      WHERE holding.cooker_id = p_cooker_id AND holding.status = 'open'
    ) THEN
      RAISE EXCEPTION 'Complete the transfer to this Cooker before starting it';
    END IF;
    RAISE EXCEPTION 'This Cooker is empty. Issue paddy to it and complete the transfer first';
  END IF;

  IF COALESCE(v_holding_quantity, 0) > 0 THEN
    UPDATE public.cooker_holding_entries
    SET status = 'closed', closed_at = v_event_at
    WHERE id = ANY(v_holding_ids);

    SELECT holding.plant_batch_id INTO v_first_plant_batch
    FROM public.cooker_holding_entries AS holding
    WHERE holding.id = ANY(v_holding_ids)
    ORDER BY holding.transferred_at, holding.entered_at, holding.id
    LIMIT 1;

    SELECT allocation.source_silo_id INTO v_first_silo
    FROM public.plant_batch_source_allocations AS allocation
    WHERE allocation.plant_batch_id = v_first_plant_batch
    ORDER BY allocation.created_at, allocation.id
    LIMIT 1;

    SELECT string_agg(DISTINCT NULLIF(trim(pb.process), ''), ', '),
           string_agg(DISTINCT NULLIF(trim(pb.variety), ''), ', ')
    INTO v_process, v_variety
    FROM public.cooker_holding_entries AS holding
    JOIN public.plant_batches AS pb ON pb.id = holding.plant_batch_id
    WHERE holding.id = ANY(v_holding_ids);
  END IF;

  IF v_operation_id IS NULL THEN
    v_operation_id := gen_random_uuid();
    v_batch_number := nextval('public.cooker_plant_batch_seq');
    INSERT INTO public.cooker_operations(
      id, cooker_id, source_paddy_silo_id, plant_batch_id, quantity, process, process_done,
      source_process, source_variety, status, issued_at, transfer_completed_at, cooking_started_at,
      batch_number, target_duration_seconds, lifecycle_version
    ) VALUES (
      v_operation_id, p_cooker_id, v_first_silo, v_first_plant_batch, v_holding_quantity,
      COALESCE(v_process, 'raw rice'), p_process_done,
      COALESCE(v_process, 'raw rice'), COALESCE(v_variety, 'Mixed'), 'cooking', v_event_at, v_event_at, v_event_at,
      v_batch_number, NULLIF(p_target_duration_seconds, 0), 'clean_v1'
    );
    INSERT INTO public.cooker_plant_batches(
      cooker_operation_id, batch_number, total_quantity, remaining_quantity,
      process, process_done, variety, status
    ) VALUES (
      v_operation_id, v_batch_number, v_holding_quantity, v_holding_quantity,
      COALESCE(v_process, 'raw rice'), p_process_done, COALESCE(v_variety, 'Mixed'), 'cooking'
    );
  ELSE
    UPDATE public.cooker_operations
    SET quantity = quantity + COALESCE(v_holding_quantity, 0),
        status = 'cooking',
        process_done = p_process_done,
        cooking_started_at = COALESCE(cooking_started_at, v_event_at),
        cooking_completed_at = NULL,
        target_duration_seconds = NULLIF(p_target_duration_seconds, 0),
        updated_at = v_event_at
    WHERE id = v_operation_id;
    UPDATE public.cooker_plant_batches
    SET total_quantity = total_quantity + COALESCE(v_holding_quantity, 0),
        remaining_quantity = remaining_quantity + COALESCE(v_holding_quantity, 0),
        process_done = p_process_done,
        status = 'cooking',
        updated_at = v_event_at
    WHERE cooker_operation_id = v_operation_id;
    UPDATE public.cooked_plant_batches
    SET total_quantity = total_quantity + COALESCE(v_holding_quantity, 0),
        remaining_quantity = remaining_quantity + COALESCE(v_holding_quantity, 0),
        process_done = p_process_done,
        updated_at = v_event_at
    WHERE cooker_operation_id = v_operation_id AND status = 'active';
  END IF;

  IF COALESCE(v_holding_quantity, 0) > 0 THEN
    INSERT INTO public.cooker_operation_sources(
      cooker_operation_id, source_paddy_silo_id, plant_batch_id, quantity
    )
    SELECT v_operation_id,
      (SELECT allocation.source_silo_id FROM public.plant_batch_source_allocations AS allocation
       WHERE allocation.plant_batch_id = holding.plant_batch_id
       ORDER BY allocation.created_at, allocation.id LIMIT 1),
      holding.plant_batch_id, holding.quantity
    FROM public.cooker_holding_entries AS holding
    WHERE holding.id = ANY(v_holding_ids);

    INSERT INTO public.cooked_plant_batch_sources(
      cooked_plant_batch_id, source_paddy_silo_id, plant_batch_id, quantity
    )
    SELECT cooked.id,
      (SELECT allocation.source_silo_id FROM public.plant_batch_source_allocations AS allocation
       WHERE allocation.plant_batch_id = holding.plant_batch_id
       ORDER BY allocation.created_at, allocation.id LIMIT 1),
      holding.plant_batch_id, holding.quantity
    FROM public.cooker_holding_entries AS holding
    JOIN public.cooked_plant_batches AS cooked
      ON cooked.cooker_operation_id = v_operation_id AND cooked.status = 'active'
    WHERE holding.id = ANY(v_holding_ids)
    ON CONFLICT DO NOTHING;

    UPDATE public.analysis_records AS analysis
    SET processing_load_id = v_operation_id
    WHERE analysis.plant_batch_id IN (
        SELECT holding.plant_batch_id FROM public.cooker_holding_entries AS holding
        WHERE holding.id = ANY(v_holding_ids)
      )
      AND analysis.processing_load_id IS NULL
      AND analysis.analysis_scope <> 'combined';
  END IF;

  SELECT COALESCE(MAX(run.run_number), 0) + 1 INTO v_run_number
  FROM public.cooker_runs AS run
  WHERE run.cooker_operation_id = v_operation_id;

  INSERT INTO public.cooker_runs(
    cooker_operation_id, run_number, started_at, process_done, target_duration_seconds
  ) VALUES (
    v_operation_id, v_run_number, v_event_at, p_process_done, NULLIF(p_target_duration_seconds, 0)
  );

  UPDATE public.storage_places
  SET activity_status = 'cooking',
      loading_process = COALESCE(v_process, loading_process),
      loading_variety = COALESCE(v_variety, loading_variety)
  WHERE id = p_cooker_id;

  INSERT INTO public.storage_activity_events(
    physical_place_id, event_type, workflow_type, workflow_id, quantity, unit,
    destination_place_id, event_at, metadata, created_by, processing_load_id
  )
  SELECT p_cooker_id, 'cooking_started', 'cooking', v_operation_id, operation.quantity, 'qtl',
    p_cooker_id, v_event_at,
    jsonb_build_object('process', operation.process, 'variety', operation.source_variety,
      'process_done', p_process_done, 'run_number', v_run_number),
    auth.uid(), v_operation_id
  FROM public.cooker_operations AS operation WHERE operation.id = v_operation_id;

  RETURN v_operation_id;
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
      v_source.quantity, 'qtl', v_source.source_paddy_silo_id, v_operation.cooker_id,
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
    v_operation.quantity, 'qtl', NULL, v_operation.cooker_id, v_event_at,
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
BEGIN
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
      AND place.type IN ('paddy_silo', 'mill_paddy_silo')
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
      v_allocation.quantity, 'qtl', v_allocation.source_silo_id, v_holding.cooker_id, v_event_at,
      jsonb_build_object('plant_batch_id', v_holding.plant_batch_id, 'holding_entry_id', v_holding.id,
        'process', v_plant_batch.process, 'variety', v_plant_batch.variety, 'lifecycle_version', 'clean_v1'),
      auth.uid(), v_holding.plant_batch_id
    ),
    (
      v_holding.cooker_id, 'loaded', 'cooker_load', v_holding.id,
      v_allocation.quantity, 'qtl', v_allocation.source_silo_id, v_holding.cooker_id, v_event_at,
      jsonb_build_object('plant_batch_id', v_holding.plant_batch_id, 'holding_entry_id', v_holding.id,
        'process', v_plant_batch.process, 'variety', v_plant_batch.variety, 'lifecycle_version', 'clean_v1'),
      auth.uid(), v_holding.plant_batch_id
    );
  END LOOP;

  IF v_total_quantity <= 0 OR v_total_quantity <> v_holding.quantity THEN
    RAISE EXCEPTION 'Holding quantity does not match source allocations';
  END IF;

  UPDATE public.cooker_holding_entries
  SET transferred_at = v_event_at
  WHERE id = v_holding.id;

  UPDATE public.storage_places
  SET quantity = COALESCE(quantity, 0) + v_total_quantity,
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

-- ===== plant/09_boiler_history_label.sql
CREATE OR REPLACE FUNCTION public.batch_history_stages(p_batch_id uuid, p_depth integer DEFAULT 0)
 RETURNS SETOF jsonb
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
  IF p_batch_id IS NULL OR p_depth > 8 THEN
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

    RETURN NEXT jsonb_build_object(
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

      RETURN NEXT jsonb_build_object(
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

  FOREACH v_source IN ARRAY v_sources
  LOOP
    CONTINUE WHEN v_source IS NULL OR v_source = p_batch_id;
    RETURN QUERY SELECT s FROM public.batch_history_stages(v_source, p_depth + 1) AS s;
  END LOOP;
END;
$function$;



-- ===== settings_and_drafts.sql =====
CREATE TABLE public.badge_presets (
  preset_key text PRIMARY KEY CHECK (preset_key IN ('moisture_pct', 'deduction_pct', 'bag_size', 'quantity_step')),
  items jsonb NOT NULL DEFAULT '[]'::jsonb CHECK (jsonb_typeof(items) = 'array' AND jsonb_array_length(items) <= 4),
  updated_by uuid,
  updated_at timestamptz NOT NULL DEFAULT now()
);

GRANT SELECT, INSERT, UPDATE, DELETE ON public.badge_presets TO authenticated;
GRANT ALL ON public.badge_presets TO service_role;

ALTER TABLE public.badge_presets ENABLE ROW LEVEL SECURITY;

CREATE POLICY badge_presets_read_staff ON public.badge_presets
  FOR SELECT TO authenticated
  USING ((SELECT public.is_staff((SELECT auth.uid()))));

CREATE POLICY badge_presets_insert_settings_tab ON public.badge_presets
  FOR INSERT TO authenticated
  WITH CHECK (EXISTS (
    SELECT 1 FROM public.user_tab_permissions p
    WHERE p.user_id = (SELECT auth.uid()) AND p.tab_path = '/settings'
  ));

CREATE POLICY badge_presets_update_settings_tab ON public.badge_presets
  FOR UPDATE TO authenticated
  USING (EXISTS (
    SELECT 1 FROM public.user_tab_permissions p
    WHERE p.user_id = (SELECT auth.uid()) AND p.tab_path = '/settings'
  ))
  WITH CHECK (EXISTS (
    SELECT 1 FROM public.user_tab_permissions p
    WHERE p.user_id = (SELECT auth.uid()) AND p.tab_path = '/settings'
  ));

CREATE POLICY badge_presets_delete_settings_tab ON public.badge_presets
  FOR DELETE TO authenticated
  USING (EXISTS (
    SELECT 1 FROM public.user_tab_permissions p
    WHERE p.user_id = (SELECT auth.uid()) AND p.tab_path = '/settings'
  ));

ALTER TABLE public.user_tab_permissions DROP CONSTRAINT user_tab_permissions_tab_path_check;
ALTER TABLE public.user_tab_permissions ADD CONSTRAINT user_tab_permissions_tab_path_check
  CHECK (tab_path = ANY (ARRAY['/dashboard', '/transactions', '/inventory', '/intake', '/batches',
    '/production', '/plant', '/mill', '/production-output', '/sales', '/input-batches', '/silos',
    '/pending-amounts', '/accountant-batches', '/expenses', '/collections', '/cashbook', '/bankbook',
    '/loans', '/suppliers', '/customers', '/parties', '/govt-obligations', '/reports', '/users',
    '/attendance', '/storage', '/settings', '@action:issue_to_production_manager']));

-- Existing Owners get the new Settings tab.
INSERT INTO public.user_tab_permissions (user_id, tab_path)
SELECT DISTINCT r.user_id, '/settings'
FROM public.user_roles r
WHERE r.role = 'owner'
  AND NOT EXISTS (
    SELECT 1 FROM public.user_tab_permissions p
    WHERE p.user_id = r.user_id AND p.tab_path = '/settings'
  );

CREATE OR REPLACE FUNCTION public.replace_user_tab_permissions(p_user_id uuid, p_tab_paths text[])
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
BEGIN
  IF NOT public.is_owner(auth.uid()) THEN
    RAISE EXCEPTION 'Only Owners can manage tab access.';
  END IF;

  IF p_user_id IS NULL OR p_tab_paths IS NULL OR cardinality(p_tab_paths) = 0 THEN
    RAISE EXCEPTION 'Select at least one tab.';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM unnest(p_tab_paths) AS requested(path)
    WHERE requested.path <> '@action:issue_to_production_manager'
  ) THEN
    RAISE EXCEPTION 'Select at least one tab.';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.profiles WHERE id = p_user_id) THEN
    RAISE EXCEPTION 'User not found.';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM unnest(p_tab_paths) AS requested(path)
    WHERE requested.path IS NULL
       OR requested.path NOT IN (
         '/dashboard', '/transactions', '/inventory', '/intake', '/batches',
         '/production', '/plant', '/mill', '/production-output', '/sales',
         '/input-batches', '/silos', '/pending-amounts', '/accountant-batches',
         '/expenses', '/collections', '/cashbook', '/bankbook', '/loans',
         '/suppliers', '/customers', '/parties', '/govt-obligations', '/reports',
         '/users', '/attendance', '/storage', '/settings',
         '@action:issue_to_production_manager'
       )
  ) THEN
    RAISE EXCEPTION 'One or more selected tabs are invalid.';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM unnest(p_tab_paths) AS requested(path)
    WHERE requested.path IN ('/users', '/attendance', '/storage')
  ) AND NOT EXISTS (
    SELECT 1
    FROM public.user_roles
    WHERE user_id = p_user_id AND role = 'owner'
  ) THEN
    RAISE EXCEPTION 'Only Owners can access administration tabs.';
  END IF;

  DELETE FROM public.user_tab_permissions
  WHERE user_id = p_user_id;

  INSERT INTO public.user_tab_permissions (user_id, tab_path)
  SELECT p_user_id, requested.path
  FROM (SELECT DISTINCT unnest(p_tab_paths) AS path) AS requested;
END;
$function$;CREATE TABLE public.intake_drafts (
  draft_key text PRIMARY KEY CHECK (draft_key ~ '^(new|unload):[0-9a-f-]{36}$'),
  data jsonb NOT NULL,
  updated_by uuid DEFAULT auth.uid(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

GRANT SELECT, INSERT, UPDATE, DELETE ON public.intake_drafts TO authenticated;
GRANT ALL ON public.intake_drafts TO service_role;

ALTER TABLE public.intake_drafts ENABLE ROW LEVEL SECURITY;

CREATE POLICY intake_drafts_staff_access ON public.intake_drafts
  FOR ALL TO authenticated
  USING ((SELECT public.is_staff((SELECT auth.uid()))))
  WITH CHECK ((SELECT public.is_staff((SELECT auth.uid()))));

-- ===== 20_move_grain_between_any_containers.sql =====
-- Grain may now be moved between any two kinds of container.
ALTER TABLE public.storage_activity_events DROP CONSTRAINT storage_activity_events_workflow_type_check;
ALTER TABLE public.storage_activity_events ADD CONSTRAINT storage_activity_events_workflow_type_check
  CHECK (workflow_type = ANY (ARRAY['paddy_intake', 'issue_to_production', 'issue_to_dryer', 'drying', 'dryer_unload',
    'cooker_load', 'cooking', 'cooker_unload', 'issue_to_mill', 'rice_silo_transfer', 'final_rice_transfer', 'storage_transfer']));

-- Takes stock out of a godown's lots, oldest first.
CREATE OR REPLACE FUNCTION public.take_from_godown_lots(p_godown_id uuid, p_quantity numeric)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_lot record;
  v_left numeric := COALESCE(p_quantity, 0);
  v_take numeric;
BEGIN
  FOR v_lot IN
    SELECT lot.id, lot.quantity_qtl
    FROM public.godown_lot_inventory AS lot
    WHERE lot.godown_id = p_godown_id AND lot.quantity_qtl > 0
    ORDER BY lot.updated_at, lot.created_at, lot.id
    FOR UPDATE
  LOOP
    EXIT WHEN v_left <= 0.0001;
    v_take := LEAST(v_left, v_lot.quantity_qtl);
    UPDATE public.godown_lot_inventory
    SET quantity_qtl = quantity_qtl - v_take, updated_at = now()
    WHERE id = v_lot.id;
    v_left := v_left - v_take;
  END LOOP;
END;
$function$;
REVOKE ALL ON FUNCTION public.take_from_godown_lots(uuid, numeric) FROM PUBLIC, anon, authenticated;

-- Grain unloaded from one machine straight into another arrives as a load that machine can start,
-- the same record an issue from a silo leaves once its transfer is complete.
CREATE OR REPLACE FUNCTION public.receive_into_machine(
  p_machine_id uuid, p_quantity numeric, p_source_place_id uuid,
  p_source_batch_type text, p_source_batch_id uuid, p_event_at timestamptz DEFAULT now()
)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_type text;
  v_plant_batch_id uuid := gen_random_uuid();
BEGIN
  SELECT place.type INTO v_type FROM public.storage_places AS place WHERE place.id = p_machine_id;
  IF v_type IS NULL OR v_type NOT IN ('dryer', 'cooker', 'boiler') OR COALESCE(p_quantity, 0) <= 0 THEN
    RETURN NULL;
  END IF;

  INSERT INTO public.plant_batches(
    id, drying_session_id, plant_batch_number, originating_issue_id,
    source_batch_type, source_batch_id, issued_quantity, lifecycle_version
  ) VALUES (
    v_plant_batch_id, 'clean-issue-' || gen_random_uuid()::text, nextval('public.plant_batch_seq'), NULL,
    p_source_batch_type, p_source_batch_id, p_quantity, 'clean_v1'
  );

  IF v_type = 'dryer' THEN
    INSERT INTO public.dryer_holding_entries(dryer_id, plant_batch_id, quantity, status, entered_at, transferred_at)
    VALUES (p_machine_id, v_plant_batch_id, p_quantity, 'open', p_event_at, p_event_at);
  ELSE
    INSERT INTO public.cooker_holding_entries(cooker_id, plant_batch_id, quantity, status, entered_at, transferred_at)
    VALUES (p_machine_id, v_plant_batch_id, p_quantity, 'open', p_event_at, p_event_at);
  END IF;

  INSERT INTO public.plant_batch_source_allocations(
    plant_batch_id, source_silo_id, source_batch_type, source_batch_id, source_issue_id, quantity
  ) VALUES (
    v_plant_batch_id, p_source_place_id, p_source_batch_type, p_source_batch_id, NULL, p_quantity
  );
  RETURN v_plant_batch_id;
END;
$function$;
REVOKE ALL ON FUNCTION public.receive_into_machine(uuid, numeric, uuid, text, uuid, timestamptz) FROM PUBLIC, anon, authenticated;

-- A direct move between two storage silos of any kind. Each lot keeps its batch, variety,
-- process and process done, so the destination shows exactly what arrived.
CREATE OR REPLACE FUNCTION public.move_stock_between_storage(
  p_source_id uuid, p_destination_id uuid, p_lots jsonb, p_remarks text DEFAULT NULL
)
 RETURNS numeric
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_kinds text[] := ARRAY['paddy_silo', 'mill_paddy_silo', 'godown_silos', 'rice_silo', 'final_rice_silo'];
  v_source public.storage_places;
  v_destination public.storage_places;
  v_source_qty numeric;
  v_lot jsonb;
  v_qty numeric;
  v_total numeric := 0;
  v_event_at timestamptz := now();
  v_event_id uuid;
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
  IF v_destination.capacity IS NOT NULL
     AND COALESCE(v_destination.quantity, 0) + v_total > v_destination.capacity + 0.0001 THEN
    RAISE EXCEPTION '% does not have enough room left', v_destination.name;
  END IF;

  FOR v_lot IN SELECT value FROM jsonb_array_elements(p_lots)
  LOOP
    v_qty := COALESCE(NULLIF(v_lot->>'quantity', '')::numeric, 0);
    CONTINUE WHEN v_qty <= 0;

    -- Movement record the Silos and Plant screens read: left the source, arrived in the destination.
    INSERT INTO public.drying_events(
      paddy_silo_id, unload_silo_id, qty, status, created_at, unloaded_at,
      process, variety, process_done, issued_group_key,
      plant_batch_id, dried_plant_batch_id, cooked_plant_batch_id, paddy_issued_for_production_id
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
        WHERE issue.id = NULLIF(v_lot->>'paddy_issued_for_production_id', '')::uuid)
    )
    RETURNING id INTO v_event_id;

    IF v_destination.type = 'godown_silos' THEN
      INSERT INTO public.godown_lot_inventory (godown_id, lot_number, quantity_qtl)
      VALUES (p_destination_id, COALESCE(NULLIF(trim(COALESCE(v_lot->>'lot_number', '')), ''), '—'), v_qty)
      ON CONFLICT (godown_id, lot_number) DO UPDATE
      SET quantity_qtl = godown_lot_inventory.quantity_qtl + EXCLUDED.quantity_qtl,
          updated_at = v_event_at;
    END IF;
  END LOOP;

  IF v_source.type = 'godown_silos' THEN
    PERFORM public.take_from_godown_lots(p_source_id, v_total);
  END IF;

  UPDATE public.storage_places
  SET quantity = GREATEST(0, v_source_qty - v_total),
      loading_process = CASE WHEN v_source_qty - v_total <= 0.0001 THEN NULL ELSE loading_process END,
      loading_variety = CASE WHEN v_source_qty - v_total <= 0.0001 THEN NULL ELSE loading_variety END,
      remarks = COALESCE(NULLIF(trim(COALESCE(p_remarks, '')), ''), remarks)
  WHERE id = p_source_id;

  UPDATE public.storage_places
  SET quantity = COALESCE(quantity, 0) + v_total,
      loaded_at = v_event_at
  WHERE id = p_destination_id;

  INSERT INTO public.storage_activity_events(
    physical_place_id, event_type, workflow_type, workflow_id, quantity, unit,
    source_place_id, destination_place_id, event_at, metadata, created_by
  ) VALUES
  (p_source_id, 'unloaded', 'storage_transfer', v_event_id, v_total, 'qtl',
    p_source_id, p_destination_id, v_event_at,
    jsonb_strip_nulls(jsonb_build_object('remarks', NULLIF(trim(COALESCE(p_remarks, '')), ''))), auth.uid()),
  (p_destination_id, 'loaded', 'storage_transfer', v_event_id, v_total, 'qtl',
    p_source_id, p_destination_id, v_event_at,
    jsonb_strip_nulls(jsonb_build_object('remarks', NULLIF(trim(COALESCE(p_remarks, '')), ''))), auth.uid());

  RETURN v_total;
END;
$function$;
REVOKE ALL ON FUNCTION public.move_stock_between_storage(uuid, uuid, jsonb, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.move_stock_between_storage(uuid, uuid, jsonb, text) TO authenticated;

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
BEGIN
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

  PERFORM 1
  FROM public.storage_places
  WHERE id = p_equipment_id
    AND (type = v_place_type OR (v_equipment_type = 'cooker' AND type IN ('cooker', 'boiler')))
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Holding equipment not found';
  END IF;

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
      AND type IN ('paddy_silo', 'mill_paddy_silo', 'godown_silos', 'rice_silo', 'final_rice_silo')
    FOR UPDATE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Source silo not found';
    END IF;

    IF v_first_source_batch_id IS NULL THEN
      v_first_source_batch_id := v_source_batch_id;
      v_first_source_batch_type := v_source_batch_type;
      v_first_source_issue_id := v_source_issue_id;
      v_first_process := NULLIF(v_allocation->>'process', '');
    END IF;
    v_total_quantity := v_total_quantity + v_quantity;
  END LOOP;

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
      v_source.quantity, 'qtl', v_source.source_silo_id, p_equipment_id, v_event_at,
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
    v_total_quantity, 'qtl',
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
  v_order integer := 0;
BEGIN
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
    SELECT place.quantity INTO v_source_quantity
    FROM public.storage_places AS place
    WHERE place.id = v_allocation.source_silo_id
      AND place.type IN ('paddy_silo', 'mill_paddy_silo', 'godown_silos', 'rice_silo', 'final_rice_silo')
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
               WHERE place.id = v_allocation.source_silo_id AND place.type = 'godown_silos') THEN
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
      v_allocation.quantity, 'qtl', v_allocation.source_silo_id, v_holding.dryer_id, v_event_at,
      jsonb_build_object('plant_batch_id', v_holding.plant_batch_id, 'holding_entry_id', v_holding.id,
        'process', v_plant_batch.process, 'variety', v_plant_batch.variety, 'lifecycle_version', 'clean_v1'),
      auth.uid(), v_holding.plant_batch_id
    ),
    (
      v_holding.dryer_id, 'loaded', 'issue_to_dryer', v_holding.id,
      v_allocation.quantity, 'qtl', v_allocation.source_silo_id, v_holding.dryer_id, v_event_at,
      jsonb_build_object('plant_batch_id', v_holding.plant_batch_id, 'holding_entry_id', v_holding.id,
        'process', v_plant_batch.process, 'variety', v_plant_batch.variety, 'lifecycle_version', 'clean_v1'),
      auth.uid(), v_holding.plant_batch_id
    );
  END LOOP;

  IF v_total_quantity <= 0 OR v_total_quantity <> v_holding.quantity THEN
    RAISE EXCEPTION 'Holding quantity does not match source allocations';
  END IF;

  UPDATE public.dryer_holding_entries
  SET transferred_at = v_event_at
  WHERE id = v_holding.id;

  UPDATE public.storage_places AS place
  SET quantity = COALESCE(place.quantity, 0) + v_total_quantity,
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
BEGIN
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
      AND place.type IN ('paddy_silo', 'mill_paddy_silo', 'godown_silos', 'rice_silo', 'final_rice_silo')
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
               WHERE place.id = v_allocation.source_silo_id AND place.type = 'godown_silos') THEN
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
      v_allocation.quantity, 'qtl', v_allocation.source_silo_id, v_holding.cooker_id, v_event_at,
      jsonb_build_object('plant_batch_id', v_holding.plant_batch_id, 'holding_entry_id', v_holding.id,
        'process', v_plant_batch.process, 'variety', v_plant_batch.variety, 'lifecycle_version', 'clean_v1'),
      auth.uid(), v_holding.plant_batch_id
    ),
    (
      v_holding.cooker_id, 'loaded', 'cooker_load', v_holding.id,
      v_allocation.quantity, 'qtl', v_allocation.source_silo_id, v_holding.cooker_id, v_event_at,
      jsonb_build_object('plant_batch_id', v_holding.plant_batch_id, 'holding_entry_id', v_holding.id,
        'process', v_plant_batch.process, 'variety', v_plant_batch.variety, 'lifecycle_version', 'clean_v1'),
      auth.uid(), v_holding.plant_batch_id
    );
  END LOOP;

  IF v_total_quantity <= 0 OR v_total_quantity <> v_holding.quantity THEN
    RAISE EXCEPTION 'Holding quantity does not match source allocations';
  END IF;

  UPDATE public.cooker_holding_entries
  SET transferred_at = v_event_at
  WHERE id = v_holding.id;

  UPDATE public.storage_places
  SET quantity = COALESCE(quantity, 0) + v_total_quantity,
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

CREATE OR REPLACE FUNCTION public.complete_unload_batch(p_active_batch_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_active_batch record;
  v_batch public.dried_plant_batches;
  v_dryer_id uuid;
  v_unload_quantity numeric(12,3);
  v_total_allocated numeric(12,3) := 0;
  v_new_unloaded numeric(12,3);
  v_new_remaining numeric(12,3);
  v_allocation record;
  v_target_silo record;
  v_source_issue_id uuid;
  v_plant_batch_id uuid;
  v_batch_process text;
  v_batch_variety text;
  v_event_at timestamptz := now();
BEGIN
  SELECT * INTO v_active_batch
  FROM public.active_unload_batches
  WHERE id = p_active_batch_id AND status = 'transfer_pending'
  FOR UPDATE;
  IF v_active_batch.id IS NULL THEN
    RAISE EXCEPTION 'Active unload batch not found or already completed';
  END IF;

  SELECT batch.* INTO v_batch
  FROM public.dried_plant_batches AS batch
  WHERE batch.id = v_active_batch.dried_plant_batch_id
  FOR UPDATE;

  v_dryer_id := v_active_batch.dryer_id;
  v_unload_quantity := v_active_batch.unload_quantity;

  SELECT COALESCE(SUM(quantity), 0) INTO v_total_allocated
  FROM public.active_unload_destinations
  WHERE active_unload_batch_id = p_active_batch_id;
  IF ABS(v_total_allocated - v_unload_quantity) > 0.0001 THEN
    RAISE EXCEPTION 'Allocation total (%) does not match unload quantity (%)', v_total_allocated, v_unload_quantity;
  END IF;

  v_new_unloaded := COALESCE(v_batch.unloaded_quantity, 0) + v_total_allocated;
  IF v_new_unloaded > COALESCE(v_batch.total_quantity, 0) + 0.0001 THEN
    RAISE EXCEPTION 'Cannot unload more than the batch holds';
  END IF;
  v_new_remaining := GREATEST(0, COALESCE(v_batch.total_quantity, 0) - v_new_unloaded);

  SELECT source.plant_batch_id INTO v_plant_batch_id
  FROM public.dried_plant_batch_sources AS source
  WHERE source.dried_plant_batch_id = v_batch.id AND source.plant_batch_id IS NOT NULL
  ORDER BY source.created_at, source.id
  LIMIT 1;

  SELECT issue.id INTO v_source_issue_id
  FROM public.dried_plant_batch_sources AS source
  JOIN public.plant_batch_source_allocations AS allocation ON allocation.plant_batch_id = source.plant_batch_id
  JOIN public.paddy_issued_for_production AS issue ON issue.id = allocation.source_issue_id
  WHERE source.dried_plant_batch_id = v_batch.id
  ORDER BY allocation.created_at
  LIMIT 1;

  v_batch_process := NULLIF(trim(COALESCE(v_batch.process, '')), '');
  v_batch_variety := NULLIF(trim(COALESCE(v_batch.variety, '')), '');
  IF v_batch_process IS NULL OR v_batch_variety IS NULL OR v_source_issue_id IS NULL THEN
    SELECT COALESCE(v_source_issue_id, de.paddy_issued_for_production_id),
           COALESCE(v_batch_process, NULLIF(trim(de.process), '')),
           COALESCE(v_batch_variety, NULLIF(trim(de.variety), ''))
    INTO v_source_issue_id, v_batch_process, v_batch_variety
    FROM public.dried_plant_batch_sources dpbs
    JOIN public.drying_events de ON de.plant_batch_id = dpbs.plant_batch_id
    WHERE dpbs.dried_plant_batch_id = v_batch.id
    ORDER BY (de.paddy_issued_for_production_id IS NULL), de.created_at
    LIMIT 1;
  END IF;

  FOR v_allocation IN
    SELECT aud.id, aud.target_silo_id, aud.quantity, aud.lot_number
    FROM public.active_unload_destinations aud
    WHERE aud.active_unload_batch_id = p_active_batch_id
    ORDER BY aud.created_at, aud.id
  LOOP
    UPDATE public.storage_places
    SET quantity = COALESCE(quantity, 0) + v_allocation.quantity,
        activity_status = 'holding',
        loaded_at = v_event_at,
        loading_qty_qtl = GREATEST(0, COALESCE(loading_qty_qtl, 0) - v_allocation.quantity),
        loading_process = COALESCE(v_batch_process, loading_process),
        loading_variety = COALESCE(v_batch_variety, loading_variety),
        drying_status = 'holding'
    WHERE id = v_allocation.target_silo_id
    RETURNING * INTO v_target_silo;

    IF v_target_silo.type = 'godown_silos' THEN
      INSERT INTO public.godown_lot_inventory (godown_id, lot_number, quantity_qtl)
      VALUES (v_allocation.target_silo_id, COALESCE(v_allocation.lot_number, '—'), v_allocation.quantity)
      ON CONFLICT (godown_id, lot_number) DO UPDATE
      SET quantity_qtl = godown_lot_inventory.quantity_qtl + EXCLUDED.quantity_qtl,
          updated_at = v_event_at;
    END IF;

    -- Movement record the Silos and Plant screens read: dried paddy arrived in this silo.
    INSERT INTO public.drying_events (
      dryer_id, paddy_silo_id, unload_silo_id, qty, status, created_at, unloaded_at,
      paddy_issued_for_production_id, process, variety, plant_batch_id, dried_plant_batch_id
    ) VALUES (
      v_dryer_id, NULL, v_allocation.target_silo_id, v_allocation.quantity, 'unloaded',
      v_event_at, v_event_at, v_source_issue_id, v_batch_process, v_batch_variety,
      v_plant_batch_id, v_batch.id
    );

    -- Into another dryer, a cooker or a boiler: it arrives as a load that machine can start.
    PERFORM public.receive_into_machine(
      v_allocation.target_silo_id, v_allocation.quantity, v_dryer_id, 'dried_plant_batch', v_batch.id, v_event_at
    );
  END LOOP;

  UPDATE public.dried_plant_batches
  SET unloaded_quantity = v_new_unloaded,
      remaining_quantity = v_new_remaining,
      status = CASE WHEN v_new_remaining <= 0 THEN 'completed' ELSE 'active' END,
      transfer_pending_at = NULL,
      transfer_completed_at = v_event_at,
      completed_at = CASE WHEN v_new_remaining <= 0 THEN v_event_at ELSE completed_at END,
      updated_at = v_event_at
  WHERE id = v_batch.id;

  PERFORM public.reconcile_dryer_storage_quantity(v_dryer_id);

  UPDATE public.storage_places AS place
  SET activity_status = 'holding',
      drying_status = 'holding',
      unloading_qty = GREATEST(0, COALESCE(place.unloading_qty, 0) - v_total_allocated),
      loading_process = CASE WHEN COALESCE(place.quantity, 0) <= 0 THEN NULL ELSE place.loading_process END,
      loading_variety = CASE WHEN COALESCE(place.quantity, 0) <= 0 THEN NULL ELSE place.loading_variety END
  WHERE place.id = v_dryer_id;

  UPDATE public.active_unload_batches
  SET status = 'completed', completed_at = v_event_at, updated_at = v_event_at
  WHERE id = p_active_batch_id;

  RETURN true;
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
BEGIN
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
    UPDATE public.storage_places
    SET quantity = COALESCE(quantity, 0) + v_dest.quantity,
        activity_status = 'holding',
        loading_qty_qtl = GREATEST(0, COALESCE(loading_qty_qtl, 0) - v_dest.quantity),
        loaded_at = v_event_at,
        loading_process = COALESCE(v_operation.process, loading_process),
        loading_variety = COALESCE(v_variety, loading_variety)
    WHERE id = v_dest.target_silo_id;

    INSERT INTO public.storage_activity_events(
      physical_place_id, event_type, workflow_type, workflow_id,
      quantity, unit, source_place_id, destination_place_id, event_at,
      metadata, created_by, processing_load_id, output_batch_id
    ) VALUES (
      v_dest.target_silo_id, 'loaded', 'cooker_unload', p_cooker_operation_id,
      v_dest.quantity, 'qtl', v_operation.cooker_id, v_dest.target_silo_id,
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
      v_dest.target_silo_id, v_dest.quantity, v_operation.cooker_id, 'cooked_plant_batch',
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
      activity_status = 'holding',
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
    v_total, 'qtl', v_operation.cooker_id, v_event_at,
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
    process, variety, plant_batch_id, cooked_plant_batch_id
  )
  SELECT destination.target_silo_id, destination.quantity, 'unloaded', v_event_at, v_event_at,
    v_operation.process, v_variety, v_operation.plant_batch_id, v_unload.cooked_plant_batch_id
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
BEGIN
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

  IF v_total <= 0 OR v_total > v_batch.remaining_quantity THEN
    RAISE EXCEPTION 'Cooker unload quantity is invalid';
  END IF;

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
    PERFORM 1
    FROM public.storage_places
    WHERE id = v_item.destination_silo_id
      AND type IN ('paddy_silo', 'mill_paddy_silo', 'godown_silos', 'dryer', 'cooker', 'boiler', 'rice_silo', 'final_rice_silo')
      AND id <> v_operation.cooker_id
    FOR UPDATE;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Invalid Cooker unload destination';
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
      'qtl',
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
    'qtl',
    v_operation.cooker_id,
    NULL,
    v_event_at,
    auth.uid()
  );

  RETURN true;
END;
$function$;


-- ===== 30_sell_rice_from_any_storage.sql =====
-- Rice can be sold from wherever it is kept, and every sale records where it was loaded from.
ALTER TABLE public.mill_settings ADD COLUMN IF NOT EXISTS sell_unpolished_rice boolean NOT NULL DEFAULT false;

ALTER TABLE public.sales ADD COLUMN IF NOT EXISTS source_place_id uuid REFERENCES public.storage_places(id) ON DELETE SET NULL;
ALTER TABLE public.sales ADD COLUMN IF NOT EXISTS source_place_name text;
CREATE INDEX IF NOT EXISTS idx_sales_source_place_id ON public.sales (source_place_id);

-- A lot of rice keeps whether it is finished (polished) or unpolished when it moves between silos.
ALTER TABLE public.drying_events ADD COLUMN IF NOT EXISTS rice_stage text;
ALTER TABLE public.drying_events ADD COLUMN IF NOT EXISTS sale_id uuid REFERENCES public.sales(id) ON DELETE SET NULL;
CREATE INDEX IF NOT EXISTS idx_drying_events_sale_id ON public.drying_events (sale_id);

CREATE OR REPLACE FUNCTION public.move_stock_between_storage(p_source_id uuid, p_destination_id uuid, p_lots jsonb, p_remarks text DEFAULT NULL::text)
 RETURNS numeric
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_kinds text[] := ARRAY['paddy_silo', 'mill_paddy_silo', 'godown_silos', 'rice_silo', 'final_rice_silo'];
  v_source public.storage_places;
  v_destination public.storage_places;
  v_source_qty numeric;
  v_lot jsonb;
  v_qty numeric;
  v_total numeric := 0;
  v_event_at timestamptz := now();
  v_event_id uuid;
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
  IF v_destination.capacity IS NOT NULL
     AND COALESCE(v_destination.quantity, 0) + v_total > v_destination.capacity + 0.0001 THEN
    RAISE EXCEPTION '% does not have enough room left', v_destination.name;
  END IF;

  FOR v_lot IN SELECT value FROM jsonb_array_elements(p_lots)
  LOOP
    v_qty := COALESCE(NULLIF(v_lot->>'quantity', '')::numeric, 0);
    CONTINUE WHEN v_qty <= 0;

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

    IF v_destination.type = 'godown_silos' THEN
      INSERT INTO public.godown_lot_inventory (godown_id, lot_number, quantity_qtl)
      VALUES (p_destination_id, COALESCE(NULLIF(trim(COALESCE(v_lot->>'lot_number', '')), ''), '—'), v_qty)
      ON CONFLICT (godown_id, lot_number) DO UPDATE
      SET quantity_qtl = godown_lot_inventory.quantity_qtl + EXCLUDED.quantity_qtl,
          updated_at = v_event_at;
    END IF;
  END LOOP;

  IF v_source.type = 'godown_silos' THEN
    PERFORM public.take_from_godown_lots(p_source_id, v_total);
  END IF;

  UPDATE public.storage_places
  SET quantity = GREATEST(0, v_source_qty - v_total),
      loading_process = CASE WHEN v_source_qty - v_total <= 0.0001 THEN NULL ELSE loading_process END,
      loading_variety = CASE WHEN v_source_qty - v_total <= 0.0001 THEN NULL ELSE loading_variety END,
      remarks = COALESCE(NULLIF(trim(COALESCE(p_remarks, '')), ''), remarks)
  WHERE id = p_source_id;

  UPDATE public.storage_places
  SET quantity = COALESCE(quantity, 0) + v_total,
      loaded_at = v_event_at
  WHERE id = p_destination_id;

  INSERT INTO public.storage_activity_events(
    physical_place_id, event_type, workflow_type, workflow_id, quantity, unit,
    source_place_id, destination_place_id, event_at, metadata, created_by
  ) VALUES
  (p_source_id, 'unloaded', 'storage_transfer', v_event_id, v_total, 'qtl',
    p_source_id, p_destination_id, v_event_at,
    jsonb_strip_nulls(jsonb_build_object('remarks', NULLIF(trim(COALESCE(p_remarks, '')), ''))), auth.uid()),
  (p_destination_id, 'loaded', 'storage_transfer', v_event_id, v_total, 'qtl',
    p_source_id, p_destination_id, v_event_at,
    jsonb_strip_nulls(jsonb_build_object('remarks', NULLIF(trim(COALESCE(p_remarks, '')), ''))), auth.uid());

  RETURN v_total;
END;
$function$;

-- Sells rice out of a final rice silo, a rice silo or a godown silo. Each lot names how much
-- it gives; a lot still on its polishing record is taken from that record, every other lot
-- leaves a 'sold' movement so the silo's lots drop by the same amount.
CREATE OR REPLACE FUNCTION public.record_rice_sale(
  _sale_date date, _dispatch_type public.dispatch_type, _customer_id uuid, _party_id uuid,
  _agency_id uuid, _quantity_qtl numeric, _rate numeric, _total_amount numeric,
  _truck_number text, _notes text, _source_place_id uuid, _lots jsonb
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_source public.storage_places;
  v_source_qty numeric;
  v_total numeric := 0;
  v_allow_unpolished boolean;
  v_sale_id uuid;
  v_lot jsonb;
  v_qty numeric;
  v_destination_id uuid;
  v_available numeric;
  v_event_at timestamptz := now();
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
  IF v_source.id IS NULL OR v_source.type NOT IN ('final_rice_silo', 'rice_silo', 'godown_silos') THEN
    RAISE EXCEPTION 'Rice can be sold from a final rice silo, a rice silo or a godown silo';
  END IF;

  IF EXISTS (
    SELECT 1 FROM jsonb_array_elements(_lots) AS lot
    WHERE COALESCE(lot->>'rice_stage', '') NOT IN ('finished', 'unpolished')
  ) THEN
    RAISE EXCEPTION 'Only rice can be sold from %', v_source.name;
  END IF;
  SELECT COALESCE(sell_unpolished_rice, false) INTO v_allow_unpolished
  FROM public.mill_settings WHERE id = 1;
  IF NOT COALESCE(v_allow_unpolished, false) AND EXISTS (
    SELECT 1 FROM jsonb_array_elements(_lots) AS lot WHERE lot->>'rice_stage' = 'unpolished'
  ) THEN
    RAISE EXCEPTION 'Selling unpolished rice is turned off in Settings';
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
        v_lot->>'rice_stage', v_sale_id
      );
    END IF;
  END LOOP;

  IF v_source.type = 'godown_silos' THEN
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
    _source_place_id, 'unloaded', 'storage_transfer', v_sale_id, _quantity_qtl, 'qtl',
    _source_place_id, v_event_at, jsonb_build_object('sale_id', v_sale_id, 'sold', true), auth.uid()
  );

  RETURN v_sale_id;
END;
$function$;

REVOKE ALL ON FUNCTION public.record_rice_sale(date, public.dispatch_type, uuid, uuid, uuid, numeric, numeric, numeric, text, text, uuid, jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.record_rice_sale(date, public.dispatch_type, uuid, uuid, uuid, numeric, numeric, numeric, text, text, uuid, jsonb) TO authenticated, service_role;


-- ===== 31_issue_to_production_kinds.sql =====
-- Issue to Production can load into the kinds of container picked in Settings.
ALTER TABLE public.mill_settings
  ADD COLUMN IF NOT EXISTS issue_to_production_kinds text[] NOT NULL DEFAULT ARRAY['paddy_silo'];

CREATE OR REPLACE FUNCTION public.complete_silo_loading(silo_id uuid, expected_issue_id uuid DEFAULT NULL::uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_issue_id uuid;
  v_qty_qtl numeric := 0;
  v_assigned_qtl numeric := 0;
  v_run record;
  v_type text;
  v_process text;
  v_variety text;
  v_lot text;
BEGIN
  SELECT sp.loading_issue_id, sp.loading_qty_qtl, sp.type, sp.loading_process, sp.loading_variety
  INTO v_issue_id, v_qty_qtl, v_type, v_process, v_variety
  FROM public.storage_places sp
  WHERE sp.id = silo_id
    AND sp.activity_status = 'loading'
    AND (expected_issue_id IS NULL OR sp.loading_issue_id = expected_issue_id)
  FOR UPDATE;

  IF NOT FOUND THEN
    RETURN;
  END IF;

  UPDATE public.storage_places sp
  SET activity_status = 'holding',
      loaded_at = now(),
      loading_completed_by = auth.uid()
  WHERE sp.id = silo_id
    AND sp.activity_status = 'loading'
    AND (expected_issue_id IS NULL OR sp.loading_issue_id = expected_issue_id);

  IF v_qty_qtl IS NOT NULL AND v_qty_qtl > 0 THEN
    UPDATE public.storage_places sp
    SET quantity = COALESCE(sp.quantity, (
          SELECT SUM(lot.quantity_qtl) FROM public.godown_lot_inventory AS lot WHERE lot.godown_id = sp.id
        ), 0) + v_qty_qtl,
        loading_qty_qtl = NULL,
        loading_issue_id = NULL,
        loading_batti_id = NULL,
        loading_process = NULL,
        loading_variety = NULL,
        loading_started_at = NULL,
        loading_started_by = NULL
    WHERE sp.id = silo_id
      AND sp.activity_status = 'holding'
      AND (expected_issue_id IS NULL OR sp.loading_issue_id = expected_issue_id OR sp.loading_issue_id IS NULL);
  ELSE
    UPDATE public.storage_places sp
    SET loading_qty_qtl = NULL,
        loading_issue_id = NULL,
        loading_batti_id = NULL,
        loading_process = NULL,
        loading_variety = NULL,
        loading_started_at = NULL,
        loading_started_by = NULL
    WHERE sp.id = silo_id
      AND sp.activity_status = 'holding';
  END IF;

  -- A paddy silo reads its lots from the issue's production records. Any other kind of
  -- container gets an arrival in the movement record instead, like every other load into it.
  IF v_type IS DISTINCT FROM 'paddy_silo' AND COALESCE(v_qty_qtl, 0) > 0 THEN
    INSERT INTO public.drying_events(
      unload_silo_id, qty, status, created_at, unloaded_at, process, variety,
      paddy_issued_for_production_id
    ) VALUES (
      silo_id, v_qty_qtl, 'unloaded', now(), now(),
      NULLIF(trim(COALESCE(v_process, '')), ''), NULLIF(trim(COALESCE(v_variety, '')), ''),
      v_issue_id
    );
    IF v_type = 'godown_silos' THEN
      SELECT NULLIF(trim(intake.lot_number), '') INTO v_lot
      FROM public.paddy_issued_for_production AS issue
      JOIN public.paddy_intakes AS intake ON intake.batch_id = issue.batch_id
      WHERE issue.id = v_issue_id AND NULLIF(trim(intake.lot_number), '') IS NOT NULL
      LIMIT 1;
      INSERT INTO public.godown_lot_inventory (godown_id, lot_number, quantity_qtl)
      VALUES (silo_id, COALESCE(v_lot, '—'), v_qty_qtl)
      ON CONFLICT (godown_id, lot_number) DO UPDATE
      SET quantity_qtl = godown_lot_inventory.quantity_qtl + EXCLUDED.quantity_qtl,
          updated_at = now();
    END IF;
  END IF;

  IF v_issue_id IS NOT NULL AND v_type = 'paddy_silo' THEN
    -- What this issue already has on this silo counts first, so records meant for another
    -- container are not pulled in.
    SELECT COALESCE(SUM(pr.paddy_used_qtl), 0) INTO v_assigned_qtl
    FROM public.production_runs pr
    WHERE pr.paddy_issued_for_production_id = v_issue_id AND pr.paddy_silo_id = silo_id;
    FOR v_run IN
      SELECT pr.id, pr.paddy_used_qtl
      FROM public.production_runs pr
      WHERE pr.paddy_issued_for_production_id = v_issue_id
        AND pr.paddy_silo_id IS NULL
      ORDER BY pr.created_at
    LOOP
      EXIT WHEN v_assigned_qtl >= COALESCE(v_qty_qtl, 0);
      UPDATE public.production_runs pr
      SET paddy_silo_id = silo_id
      WHERE pr.id = v_run.id;
      v_assigned_qtl := v_assigned_qtl + COALESCE(v_run.paddy_used_qtl, 0);
    END LOOP;
  END IF;
END;
$function$;


-- ===== 32_pick_sales_and_issue_places.sql =====
-- The places Sales may load from and Issue to Production may load into are picked in
-- Settings like the allowed destinations: one row each in transfer_destination_rules
-- (source_type 'sales' and 'issue_to_production'), kinds in destination_types and the
-- units taken out one by one in excluded_ids.
INSERT INTO public.transfer_destination_rules (source_type, destination_types, excluded_ids)
SELECT 'issue_to_production', settings.issue_to_production_kinds, '{}'
FROM public.mill_settings AS settings
WHERE settings.id = 1 AND settings.issue_to_production_kinds <> ARRAY['paddy_silo']
ON CONFLICT (source_type) DO NOTHING;

COMMENT ON COLUMN public.mill_settings.issue_to_production_kinds IS
  'DEPRECATED: replaced by the issue_to_production row in transfer_destination_rules';

CREATE OR REPLACE FUNCTION public.complete_silo_loading(silo_id uuid, expected_issue_id uuid DEFAULT NULL::uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_issue_id uuid;
  v_qty_qtl numeric := 0;
  v_assigned_qtl numeric := 0;
  v_run record;
  v_type text;
  v_process text;
  v_variety text;
  v_lot text;
  v_machine boolean;
  v_batch_id uuid;
  v_plant_batch_id uuid;
BEGIN
  SELECT sp.loading_issue_id, sp.loading_qty_qtl, sp.type, sp.loading_process, sp.loading_variety
  INTO v_issue_id, v_qty_qtl, v_type, v_process, v_variety
  FROM public.storage_places sp
  WHERE sp.id = silo_id
    AND sp.activity_status = 'loading'
    AND (expected_issue_id IS NULL OR sp.loading_issue_id = expected_issue_id)
  FOR UPDATE;

  IF NOT FOUND THEN
    RETURN;
  END IF;
  v_machine := v_type IN ('dryer', 'cooker', 'boiler');

  UPDATE public.storage_places sp
  SET activity_status = 'holding',
      loaded_at = now(),
      loading_completed_by = auth.uid()
  WHERE sp.id = silo_id
    AND sp.activity_status = 'loading'
    AND (expected_issue_id IS NULL OR sp.loading_issue_id = expected_issue_id);

  IF v_qty_qtl IS NOT NULL AND v_qty_qtl > 0 THEN
    UPDATE public.storage_places sp
    SET quantity = COALESCE(sp.quantity, (
          SELECT SUM(lot.quantity_qtl) FROM public.godown_lot_inventory AS lot WHERE lot.godown_id = sp.id
        ), 0) + CASE WHEN v_machine THEN 0 ELSE v_qty_qtl END,
        loading_qty_qtl = NULL,
        loading_issue_id = NULL,
        loading_batti_id = NULL,
        loading_process = NULL,
        loading_variety = NULL,
        loading_started_at = NULL,
        loading_started_by = NULL
    WHERE sp.id = silo_id
      AND sp.activity_status = 'holding'
      AND (expected_issue_id IS NULL OR sp.loading_issue_id = expected_issue_id OR sp.loading_issue_id IS NULL);
  ELSE
    UPDATE public.storage_places sp
    SET loading_qty_qtl = NULL,
        loading_issue_id = NULL,
        loading_batti_id = NULL,
        loading_process = NULL,
        loading_variety = NULL,
        loading_started_at = NULL,
        loading_started_by = NULL
    WHERE sp.id = silo_id
      AND sp.activity_status = 'holding';
  END IF;

  -- A paddy silo reads its lots from the issue's production records. Any other kind of
  -- container gets an arrival in the movement record instead, like every other load into it.
  IF v_machine THEN
    -- A dryer, cooker or boiler does not store the paddy: it arrives as a load that the
    -- machine can start in Plant, like an unload from another machine.
    UPDATE public.storage_places SET activity_status = NULL WHERE id = silo_id;
    IF COALESCE(v_qty_qtl, 0) > 0 THEN
      SELECT issue.batch_id INTO v_batch_id
      FROM public.paddy_issued_for_production AS issue WHERE issue.id = v_issue_id;
      v_plant_batch_id := gen_random_uuid();
      INSERT INTO public.plant_batches(
        id, drying_session_id, plant_batch_number, originating_issue_id,
        source_batch_type, source_batch_id, issued_quantity, lifecycle_version
      ) VALUES (
        v_plant_batch_id, 'clean-issue-' || gen_random_uuid()::text, nextval('public.plant_batch_seq'),
        v_issue_id, 'paddy_batch', v_batch_id, v_qty_qtl, 'clean_v1'
      );
      IF v_type = 'dryer' THEN
        INSERT INTO public.dryer_holding_entries(dryer_id, plant_batch_id, quantity, status, entered_at, transferred_at)
        VALUES (silo_id, v_plant_batch_id, v_qty_qtl, 'open', now(), now());
      ELSE
        INSERT INTO public.cooker_holding_entries(cooker_id, plant_batch_id, quantity, status, entered_at, transferred_at)
        VALUES (silo_id, v_plant_batch_id, v_qty_qtl, 'open', now(), now());
      END IF;
      INSERT INTO public.plant_batch_source_allocations(
        plant_batch_id, source_silo_id, source_batch_type, source_batch_id, source_issue_id, quantity
      ) VALUES (
        v_plant_batch_id, NULL, 'paddy_batch', v_batch_id, v_issue_id, v_qty_qtl
      );
    END IF;
  ELSIF v_type IS DISTINCT FROM 'paddy_silo' AND COALESCE(v_qty_qtl, 0) > 0 THEN
    INSERT INTO public.drying_events(
      unload_silo_id, qty, status, created_at, unloaded_at, process, variety,
      paddy_issued_for_production_id
    ) VALUES (
      silo_id, v_qty_qtl, 'unloaded', now(), now(),
      NULLIF(trim(COALESCE(v_process, '')), ''), NULLIF(trim(COALESCE(v_variety, '')), ''),
      v_issue_id
    );
    IF v_type = 'godown_silos' THEN
      SELECT NULLIF(trim(intake.lot_number), '') INTO v_lot
      FROM public.paddy_issued_for_production AS issue
      JOIN public.paddy_intakes AS intake ON intake.batch_id = issue.batch_id
      WHERE issue.id = v_issue_id AND NULLIF(trim(intake.lot_number), '') IS NOT NULL
      LIMIT 1;
      INSERT INTO public.godown_lot_inventory (godown_id, lot_number, quantity_qtl)
      VALUES (silo_id, COALESCE(v_lot, '—'), v_qty_qtl)
      ON CONFLICT (godown_id, lot_number) DO UPDATE
      SET quantity_qtl = godown_lot_inventory.quantity_qtl + EXCLUDED.quantity_qtl,
          updated_at = now();
    END IF;
  END IF;

  IF v_issue_id IS NOT NULL AND v_type = 'paddy_silo' THEN
    -- What this issue already has on this silo counts first, so records meant for another
    -- container are not pulled in.
    SELECT COALESCE(SUM(pr.paddy_used_qtl), 0) INTO v_assigned_qtl
    FROM public.production_runs pr
    WHERE pr.paddy_issued_for_production_id = v_issue_id AND pr.paddy_silo_id = silo_id;
    FOR v_run IN
      SELECT pr.id, pr.paddy_used_qtl
      FROM public.production_runs pr
      WHERE pr.paddy_issued_for_production_id = v_issue_id
        AND pr.paddy_silo_id IS NULL
      ORDER BY pr.created_at
    LOOP
      EXIT WHEN v_assigned_qtl >= COALESCE(v_qty_qtl, 0);
      UPDATE public.production_runs pr
      SET paddy_silo_id = silo_id
      WHERE pr.id = v_run.id;
      v_assigned_qtl := v_assigned_qtl + COALESCE(v_run.paddy_used_qtl, 0);
    END LOOP;
  END IF;
END;
$function$;

CREATE OR REPLACE FUNCTION public.record_rice_sale(
  _sale_date date, _dispatch_type public.dispatch_type, _customer_id uuid, _party_id uuid,
  _agency_id uuid, _quantity_qtl numeric, _rate numeric, _total_amount numeric,
  _truck_number text, _notes text, _source_place_id uuid, _lots jsonb
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_source public.storage_places;
  v_source_qty numeric;
  v_total numeric := 0;
  v_allow_unpolished boolean;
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
     OR v_source.type NOT IN ('paddy_silo', 'mill_paddy_silo', 'godown_silos', 'rice_silo', 'final_rice_silo') THEN
    RAISE EXCEPTION 'Rice can only be sold out of a silo';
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

  IF EXISTS (
    SELECT 1 FROM jsonb_array_elements(_lots) AS lot
    WHERE COALESCE(lot->>'rice_stage', '') NOT IN ('finished', 'unpolished')
  ) THEN
    RAISE EXCEPTION 'Only rice can be sold from %', v_source.name;
  END IF;
  SELECT COALESCE(sell_unpolished_rice, false) INTO v_allow_unpolished
  FROM public.mill_settings WHERE id = 1;
  IF NOT COALESCE(v_allow_unpolished, false) AND EXISTS (
    SELECT 1 FROM jsonb_array_elements(_lots) AS lot WHERE lot->>'rice_stage' = 'unpolished'
  ) THEN
    RAISE EXCEPTION 'Selling unpolished rice is turned off in Settings';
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
        v_lot->>'rice_stage', v_sale_id
      );
    END IF;
  END LOOP;

  IF v_source.type = 'godown_silos' THEN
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
    _source_place_id, 'unloaded', 'storage_transfer', v_sale_id, _quantity_qtl, 'qtl',
    _source_place_id, v_event_at, jsonb_build_object('sale_id', v_sale_id, 'sold', true), auth.uid()
  );

  RETURN v_sale_id;
END;
$function$;

REVOKE ALL ON FUNCTION public.record_rice_sale(date, public.dispatch_type, uuid, uuid, uuid, numeric, numeric, numeric, text, text, uuid, jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.record_rice_sale(date, public.dispatch_type, uuid, uuid, uuid, numeric, numeric, numeric, text, text, uuid, jsonb) TO authenticated, service_role;


-- ===== 33_godowns_and_sales_from_any_place.sql =====
-- A plain Godown is a storage place like a godown silo: grain can move into and out of it,
-- and be sold from it. Sales may load from any kind of place Settings allows, machines
-- included, and whatever is kept there can be sold (the unpolished rice switch is retired).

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
  v_order integer := 0;
BEGIN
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
      v_allocation.quantity, 'qtl', v_allocation.source_silo_id, v_holding.dryer_id, v_event_at,
      jsonb_build_object('plant_batch_id', v_holding.plant_batch_id, 'holding_entry_id', v_holding.id,
        'process', v_plant_batch.process, 'variety', v_plant_batch.variety, 'lifecycle_version', 'clean_v1'),
      auth.uid(), v_holding.plant_batch_id
    ),
    (
      v_holding.dryer_id, 'loaded', 'issue_to_dryer', v_holding.id,
      v_allocation.quantity, 'qtl', v_allocation.source_silo_id, v_holding.dryer_id, v_event_at,
      jsonb_build_object('plant_batch_id', v_holding.plant_batch_id, 'holding_entry_id', v_holding.id,
        'process', v_plant_batch.process, 'variety', v_plant_batch.variety, 'lifecycle_version', 'clean_v1'),
      auth.uid(), v_holding.plant_batch_id
    );
  END LOOP;

  IF v_total_quantity <= 0 OR v_total_quantity <> v_holding.quantity THEN
    RAISE EXCEPTION 'Holding quantity does not match source allocations';
  END IF;

  UPDATE public.dryer_holding_entries
  SET transferred_at = v_event_at
  WHERE id = v_holding.id;

  UPDATE public.storage_places AS place
  SET quantity = COALESCE(place.quantity, 0) + v_total_quantity,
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
BEGIN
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
      v_allocation.quantity, 'qtl', v_allocation.source_silo_id, v_holding.cooker_id, v_event_at,
      jsonb_build_object('plant_batch_id', v_holding.plant_batch_id, 'holding_entry_id', v_holding.id,
        'process', v_plant_batch.process, 'variety', v_plant_batch.variety, 'lifecycle_version', 'clean_v1'),
      auth.uid(), v_holding.plant_batch_id
    ),
    (
      v_holding.cooker_id, 'loaded', 'cooker_load', v_holding.id,
      v_allocation.quantity, 'qtl', v_allocation.source_silo_id, v_holding.cooker_id, v_event_at,
      jsonb_build_object('plant_batch_id', v_holding.plant_batch_id, 'holding_entry_id', v_holding.id,
        'process', v_plant_batch.process, 'variety', v_plant_batch.variety, 'lifecycle_version', 'clean_v1'),
      auth.uid(), v_holding.plant_batch_id
    );
  END LOOP;

  IF v_total_quantity <= 0 OR v_total_quantity <> v_holding.quantity THEN
    RAISE EXCEPTION 'Holding quantity does not match source allocations';
  END IF;

  UPDATE public.cooker_holding_entries
  SET transferred_at = v_event_at
  WHERE id = v_holding.id;

  UPDATE public.storage_places
  SET quantity = COALESCE(quantity, 0) + v_total_quantity,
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

CREATE OR REPLACE FUNCTION public.complete_unload_batch(p_active_batch_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_active_batch record;
  v_batch public.dried_plant_batches;
  v_dryer_id uuid;
  v_unload_quantity numeric(12,3);
  v_total_allocated numeric(12,3) := 0;
  v_new_unloaded numeric(12,3);
  v_new_remaining numeric(12,3);
  v_allocation record;
  v_target_silo record;
  v_source_issue_id uuid;
  v_plant_batch_id uuid;
  v_batch_process text;
  v_batch_variety text;
  v_event_at timestamptz := now();
BEGIN
  SELECT * INTO v_active_batch
  FROM public.active_unload_batches
  WHERE id = p_active_batch_id AND status = 'transfer_pending'
  FOR UPDATE;
  IF v_active_batch.id IS NULL THEN
    RAISE EXCEPTION 'Active unload batch not found or already completed';
  END IF;

  SELECT batch.* INTO v_batch
  FROM public.dried_plant_batches AS batch
  WHERE batch.id = v_active_batch.dried_plant_batch_id
  FOR UPDATE;

  v_dryer_id := v_active_batch.dryer_id;
  v_unload_quantity := v_active_batch.unload_quantity;

  SELECT COALESCE(SUM(quantity), 0) INTO v_total_allocated
  FROM public.active_unload_destinations
  WHERE active_unload_batch_id = p_active_batch_id;
  IF ABS(v_total_allocated - v_unload_quantity) > 0.0001 THEN
    RAISE EXCEPTION 'Allocation total (%) does not match unload quantity (%)', v_total_allocated, v_unload_quantity;
  END IF;

  v_new_unloaded := COALESCE(v_batch.unloaded_quantity, 0) + v_total_allocated;
  IF v_new_unloaded > COALESCE(v_batch.total_quantity, 0) + 0.0001 THEN
    RAISE EXCEPTION 'Cannot unload more than the batch holds';
  END IF;
  v_new_remaining := GREATEST(0, COALESCE(v_batch.total_quantity, 0) - v_new_unloaded);

  SELECT source.plant_batch_id INTO v_plant_batch_id
  FROM public.dried_plant_batch_sources AS source
  WHERE source.dried_plant_batch_id = v_batch.id AND source.plant_batch_id IS NOT NULL
  ORDER BY source.created_at, source.id
  LIMIT 1;

  SELECT issue.id INTO v_source_issue_id
  FROM public.dried_plant_batch_sources AS source
  JOIN public.plant_batch_source_allocations AS allocation ON allocation.plant_batch_id = source.plant_batch_id
  JOIN public.paddy_issued_for_production AS issue ON issue.id = allocation.source_issue_id
  WHERE source.dried_plant_batch_id = v_batch.id
  ORDER BY allocation.created_at
  LIMIT 1;

  v_batch_process := NULLIF(trim(COALESCE(v_batch.process, '')), '');
  v_batch_variety := NULLIF(trim(COALESCE(v_batch.variety, '')), '');
  IF v_batch_process IS NULL OR v_batch_variety IS NULL OR v_source_issue_id IS NULL THEN
    SELECT COALESCE(v_source_issue_id, de.paddy_issued_for_production_id),
           COALESCE(v_batch_process, NULLIF(trim(de.process), '')),
           COALESCE(v_batch_variety, NULLIF(trim(de.variety), ''))
    INTO v_source_issue_id, v_batch_process, v_batch_variety
    FROM public.dried_plant_batch_sources dpbs
    JOIN public.drying_events de ON de.plant_batch_id = dpbs.plant_batch_id
    WHERE dpbs.dried_plant_batch_id = v_batch.id
    ORDER BY (de.paddy_issued_for_production_id IS NULL), de.created_at
    LIMIT 1;
  END IF;

  FOR v_allocation IN
    SELECT aud.id, aud.target_silo_id, aud.quantity, aud.lot_number
    FROM public.active_unload_destinations aud
    WHERE aud.active_unload_batch_id = p_active_batch_id
    ORDER BY aud.created_at, aud.id
  LOOP
    UPDATE public.storage_places
    SET quantity = COALESCE(quantity, 0) + v_allocation.quantity,
        activity_status = 'holding',
        loaded_at = v_event_at,
        loading_qty_qtl = GREATEST(0, COALESCE(loading_qty_qtl, 0) - v_allocation.quantity),
        loading_process = COALESCE(v_batch_process, loading_process),
        loading_variety = COALESCE(v_batch_variety, loading_variety),
        drying_status = 'holding'
    WHERE id = v_allocation.target_silo_id
    RETURNING * INTO v_target_silo;

    IF v_target_silo.type IN ('godown', 'godown_silos') THEN
      INSERT INTO public.godown_lot_inventory (godown_id, lot_number, quantity_qtl)
      VALUES (v_allocation.target_silo_id, COALESCE(v_allocation.lot_number, '—'), v_allocation.quantity)
      ON CONFLICT (godown_id, lot_number) DO UPDATE
      SET quantity_qtl = godown_lot_inventory.quantity_qtl + EXCLUDED.quantity_qtl,
          updated_at = v_event_at;
    END IF;

    -- Movement record the Silos and Plant screens read: dried paddy arrived in this silo.
    INSERT INTO public.drying_events (
      dryer_id, paddy_silo_id, unload_silo_id, qty, status, created_at, unloaded_at,
      paddy_issued_for_production_id, process, variety, plant_batch_id, dried_plant_batch_id
    ) VALUES (
      v_dryer_id, NULL, v_allocation.target_silo_id, v_allocation.quantity, 'unloaded',
      v_event_at, v_event_at, v_source_issue_id, v_batch_process, v_batch_variety,
      v_plant_batch_id, v_batch.id
    );

    -- Into another dryer, a cooker or a boiler: it arrives as a load that machine can start.
    PERFORM public.receive_into_machine(
      v_allocation.target_silo_id, v_allocation.quantity, v_dryer_id, 'dried_plant_batch', v_batch.id, v_event_at
    );
  END LOOP;

  UPDATE public.dried_plant_batches
  SET unloaded_quantity = v_new_unloaded,
      remaining_quantity = v_new_remaining,
      status = CASE WHEN v_new_remaining <= 0 THEN 'completed' ELSE 'active' END,
      transfer_pending_at = NULL,
      transfer_completed_at = v_event_at,
      completed_at = CASE WHEN v_new_remaining <= 0 THEN v_event_at ELSE completed_at END,
      updated_at = v_event_at
  WHERE id = v_batch.id;

  PERFORM public.reconcile_dryer_storage_quantity(v_dryer_id);

  UPDATE public.storage_places AS place
  SET activity_status = 'holding',
      drying_status = 'holding',
      unloading_qty = GREATEST(0, COALESCE(place.unloading_qty, 0) - v_total_allocated),
      loading_process = CASE WHEN COALESCE(place.quantity, 0) <= 0 THEN NULL ELSE place.loading_process END,
      loading_variety = CASE WHEN COALESCE(place.quantity, 0) <= 0 THEN NULL ELSE place.loading_variety END
  WHERE place.id = v_dryer_id;

  UPDATE public.active_unload_batches
  SET status = 'completed', completed_at = v_event_at, updated_at = v_event_at
  WHERE id = p_active_batch_id;

  RETURN true;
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
BEGIN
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

  PERFORM 1
  FROM public.storage_places
  WHERE id = p_equipment_id
    AND (type = v_place_type OR (v_equipment_type = 'cooker' AND type IN ('cooker', 'boiler')))
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Holding equipment not found';
  END IF;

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

    IF v_first_source_batch_id IS NULL THEN
      v_first_source_batch_id := v_source_batch_id;
      v_first_source_batch_type := v_source_batch_type;
      v_first_source_issue_id := v_source_issue_id;
      v_first_process := NULLIF(v_allocation->>'process', '');
    END IF;
    v_total_quantity := v_total_quantity + v_quantity;
  END LOOP;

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
      v_source.quantity, 'qtl', v_source.source_silo_id, p_equipment_id, v_event_at,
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
    v_total_quantity, 'qtl',
    CASE WHEN array_length(v_source_ids, 1) = 1 THEN v_source_ids[1] ELSE NULL END,
    p_equipment_id, v_event_at,
    jsonb_strip_nulls(jsonb_build_object('plant_batch_id', v_plant_batch_id, 'holding_entry_id', v_holding_id,
      'process', v_process, 'variety', v_variety, 'lifecycle_version', 'clean_v1')),
    auth.uid(), v_plant_batch_id
  );

  RETURN v_plant_batch_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.move_stock_between_storage(p_source_id uuid, p_destination_id uuid, p_lots jsonb, p_remarks text DEFAULT NULL::text)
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
  IF v_destination.capacity IS NOT NULL
     AND COALESCE(v_destination.quantity, 0) + v_total > v_destination.capacity + 0.0001 THEN
    RAISE EXCEPTION '% does not have enough room left', v_destination.name;
  END IF;

  FOR v_lot IN SELECT value FROM jsonb_array_elements(p_lots)
  LOOP
    v_qty := COALESCE(NULLIF(v_lot->>'quantity', '')::numeric, 0);
    CONTINUE WHEN v_qty <= 0;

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

    IF v_destination.type IN ('godown', 'godown_silos') THEN
      INSERT INTO public.godown_lot_inventory (godown_id, lot_number, quantity_qtl)
      VALUES (p_destination_id, COALESCE(NULLIF(trim(COALESCE(v_lot->>'lot_number', '')), ''), '—'), v_qty)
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
  SET quantity = COALESCE(quantity, 0) + v_total,
      loaded_at = v_event_at
  WHERE id = p_destination_id;

  INSERT INTO public.storage_activity_events(
    physical_place_id, event_type, workflow_type, workflow_id, quantity, unit,
    source_place_id, destination_place_id, event_at, metadata, created_by
  ) VALUES
  (p_source_id, 'unloaded', 'storage_transfer', v_event_id, v_total, 'qtl',
    p_source_id, p_destination_id, v_event_at,
    jsonb_strip_nulls(jsonb_build_object('remarks', NULLIF(trim(COALESCE(p_remarks, '')), ''))), auth.uid()),
  (p_destination_id, 'loaded', 'storage_transfer', v_event_id, v_total, 'qtl',
    p_source_id, p_destination_id, v_event_at,
    jsonb_strip_nulls(jsonb_build_object('remarks', NULLIF(trim(COALESCE(p_remarks, '')), ''))), auth.uid());

  RETURN v_total;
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
BEGIN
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

  IF v_total <= 0 OR v_total > v_batch.remaining_quantity THEN
    RAISE EXCEPTION 'Cooker unload quantity is invalid';
  END IF;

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
    PERFORM 1
    FROM public.storage_places
    WHERE id = v_item.destination_silo_id
      AND type IN ('paddy_silo', 'mill_paddy_silo', 'godown', 'godown_silos', 'dryer', 'cooker', 'boiler', 'rice_silo', 'final_rice_silo')
      AND id <> v_operation.cooker_id
    FOR UPDATE;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Invalid Cooker unload destination';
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
      'qtl',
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
    'qtl',
    v_operation.cooker_id,
    NULL,
    v_event_at,
    auth.uid()
  );

  RETURN true;
END;
$function$;

CREATE OR REPLACE FUNCTION public.complete_silo_loading(silo_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
DECLARE
  v_issue_id uuid;
  v_still_loading int;
  v_qty_qtl numeric := 0;
  v_assigned_qtl numeric := 0;
  v_run RECORD;
BEGIN
  -- mark silo as holding and record completion time/operator; capture issue and qty
  UPDATE storage_places
  SET activity_status = 'holding',
      loaded_at = now(),
      loading_completed_by = auth.uid()
  WHERE id = silo_id
  RETURNING loading_issue_id, loading_qty_qtl INTO v_issue_id, v_qty_qtl;

  -- If we have a queued loading quantity, apply it to the silo's stored quantity (convert qtl -> ton)
  IF v_qty_qtl IS NOT NULL AND v_qty_qtl > 0 THEN
    UPDATE storage_places
    SET quantity = COALESCE(quantity, 0) + v_qty_qtl,
        -- clear loading metadata now that load is complete
        loading_qty_qtl = NULL,
        loading_issue_id = NULL,
        loading_batti_id = NULL,
        loading_process = NULL,
        loading_variety = NULL,
        loading_started_at = NULL,
        loading_started_by = NULL
    WHERE id = silo_id;
  ELSE
    -- clear loading metadata even if no qty recorded
    UPDATE storage_places
    SET loading_qty_qtl = NULL,
        loading_issue_id = NULL,
        loading_batti_id = NULL,
        loading_process = NULL,
        loading_variety = NULL,
        loading_started_at = NULL,
        loading_started_by = NULL
    WHERE id = silo_id;
  END IF;

  IF v_issue_id IS NOT NULL THEN
    -- assign production_runs for this issue to the completed silo until we've covered the loading qty
    FOR v_run IN SELECT id, paddy_used_qtl FROM production_runs WHERE paddy_issued_for_production_id = v_issue_id AND paddy_silo_id IS NULL ORDER BY created_at LOOP
      EXIT WHEN v_assigned_qtl >= COALESCE(v_qty_qtl, 0);
      UPDATE production_runs SET paddy_silo_id = silo_id WHERE id = v_run.id;
      v_assigned_qtl := v_assigned_qtl + COALESCE(v_run.paddy_used_qtl, 0);
    END LOOP;

    -- NOTE: We do NOT update paddy_issued_for_production.activity_status here because
    -- that column does not exist on that table. The issue's status should be derived
    -- from its associated silos' loading states.
  END IF;
END;
$function$;

CREATE OR REPLACE FUNCTION public.complete_silo_loading(silo_id uuid, expected_issue_id uuid DEFAULT NULL::uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_issue_id uuid;
  v_qty_qtl numeric := 0;
  v_assigned_qtl numeric := 0;
  v_run record;
  v_type text;
  v_process text;
  v_variety text;
  v_lot text;
  v_machine boolean;
  v_batch_id uuid;
  v_plant_batch_id uuid;
BEGIN
  SELECT sp.loading_issue_id, sp.loading_qty_qtl, sp.type, sp.loading_process, sp.loading_variety
  INTO v_issue_id, v_qty_qtl, v_type, v_process, v_variety
  FROM public.storage_places sp
  WHERE sp.id = silo_id
    AND sp.activity_status = 'loading'
    AND (expected_issue_id IS NULL OR sp.loading_issue_id = expected_issue_id)
  FOR UPDATE;

  IF NOT FOUND THEN
    RETURN;
  END IF;
  v_machine := v_type IN ('dryer', 'cooker', 'boiler');

  UPDATE public.storage_places sp
  SET activity_status = 'holding',
      loaded_at = now(),
      loading_completed_by = auth.uid()
  WHERE sp.id = silo_id
    AND sp.activity_status = 'loading'
    AND (expected_issue_id IS NULL OR sp.loading_issue_id = expected_issue_id);

  IF v_qty_qtl IS NOT NULL AND v_qty_qtl > 0 THEN
    UPDATE public.storage_places sp
    SET quantity = COALESCE(sp.quantity, (
          SELECT SUM(lot.quantity_qtl) FROM public.godown_lot_inventory AS lot WHERE lot.godown_id = sp.id
        ), 0) + CASE WHEN v_machine THEN 0 ELSE v_qty_qtl END,
        loading_qty_qtl = NULL,
        loading_issue_id = NULL,
        loading_batti_id = NULL,
        loading_process = NULL,
        loading_variety = NULL,
        loading_started_at = NULL,
        loading_started_by = NULL
    WHERE sp.id = silo_id
      AND sp.activity_status = 'holding'
      AND (expected_issue_id IS NULL OR sp.loading_issue_id = expected_issue_id OR sp.loading_issue_id IS NULL);
  ELSE
    UPDATE public.storage_places sp
    SET loading_qty_qtl = NULL,
        loading_issue_id = NULL,
        loading_batti_id = NULL,
        loading_process = NULL,
        loading_variety = NULL,
        loading_started_at = NULL,
        loading_started_by = NULL
    WHERE sp.id = silo_id
      AND sp.activity_status = 'holding';
  END IF;

  -- A paddy silo reads its lots from the issue's production records. Any other kind of
  -- container gets an arrival in the movement record instead, like every other load into it.
  IF v_machine THEN
    -- A dryer, cooker or boiler does not store the paddy: it arrives as a load that the
    -- machine can start in Plant, like an unload from another machine.
    UPDATE public.storage_places SET activity_status = NULL WHERE id = silo_id;
    IF COALESCE(v_qty_qtl, 0) > 0 THEN
      SELECT issue.batch_id INTO v_batch_id
      FROM public.paddy_issued_for_production AS issue WHERE issue.id = v_issue_id;
      v_plant_batch_id := gen_random_uuid();
      INSERT INTO public.plant_batches(
        id, drying_session_id, plant_batch_number, originating_issue_id,
        source_batch_type, source_batch_id, issued_quantity, lifecycle_version
      ) VALUES (
        v_plant_batch_id, 'clean-issue-' || gen_random_uuid()::text, nextval('public.plant_batch_seq'),
        v_issue_id, 'paddy_batch', v_batch_id, v_qty_qtl, 'clean_v1'
      );
      IF v_type = 'dryer' THEN
        INSERT INTO public.dryer_holding_entries(dryer_id, plant_batch_id, quantity, status, entered_at, transferred_at)
        VALUES (silo_id, v_plant_batch_id, v_qty_qtl, 'open', now(), now());
      ELSE
        INSERT INTO public.cooker_holding_entries(cooker_id, plant_batch_id, quantity, status, entered_at, transferred_at)
        VALUES (silo_id, v_plant_batch_id, v_qty_qtl, 'open', now(), now());
      END IF;
      INSERT INTO public.plant_batch_source_allocations(
        plant_batch_id, source_silo_id, source_batch_type, source_batch_id, source_issue_id, quantity
      ) VALUES (
        v_plant_batch_id, NULL, 'paddy_batch', v_batch_id, v_issue_id, v_qty_qtl
      );
    END IF;
  ELSIF v_type IS DISTINCT FROM 'paddy_silo' AND COALESCE(v_qty_qtl, 0) > 0 THEN
    INSERT INTO public.drying_events(
      unload_silo_id, qty, status, created_at, unloaded_at, process, variety,
      paddy_issued_for_production_id
    ) VALUES (
      silo_id, v_qty_qtl, 'unloaded', now(), now(),
      NULLIF(trim(COALESCE(v_process, '')), ''), NULLIF(trim(COALESCE(v_variety, '')), ''),
      v_issue_id
    );
    IF v_type IN ('godown', 'godown_silos') THEN
      SELECT NULLIF(trim(intake.lot_number), '') INTO v_lot
      FROM public.paddy_issued_for_production AS issue
      JOIN public.paddy_intakes AS intake ON intake.batch_id = issue.batch_id
      WHERE issue.id = v_issue_id AND NULLIF(trim(intake.lot_number), '') IS NOT NULL
      LIMIT 1;
      INSERT INTO public.godown_lot_inventory (godown_id, lot_number, quantity_qtl)
      VALUES (silo_id, COALESCE(v_lot, '—'), v_qty_qtl)
      ON CONFLICT (godown_id, lot_number) DO UPDATE
      SET quantity_qtl = godown_lot_inventory.quantity_qtl + EXCLUDED.quantity_qtl,
          updated_at = now();
    END IF;
  END IF;

  IF v_issue_id IS NOT NULL AND v_type = 'paddy_silo' THEN
    -- What this issue already has on this silo counts first, so records meant for another
    -- container are not pulled in.
    SELECT COALESCE(SUM(pr.paddy_used_qtl), 0) INTO v_assigned_qtl
    FROM public.production_runs pr
    WHERE pr.paddy_issued_for_production_id = v_issue_id AND pr.paddy_silo_id = silo_id;
    FOR v_run IN
      SELECT pr.id, pr.paddy_used_qtl
      FROM public.production_runs pr
      WHERE pr.paddy_issued_for_production_id = v_issue_id
        AND pr.paddy_silo_id IS NULL
      ORDER BY pr.created_at
    LOOP
      EXIT WHEN v_assigned_qtl >= COALESCE(v_qty_qtl, 0);
      UPDATE public.production_runs pr
      SET paddy_silo_id = silo_id
      WHERE pr.id = v_run.id;
      v_assigned_qtl := v_assigned_qtl + COALESCE(v_run.paddy_used_qtl, 0);
    END LOOP;
  END IF;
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
    _source_place_id, 'unloaded', 'storage_transfer', v_sale_id, _quantity_qtl, 'qtl',
    _source_place_id, v_event_at, jsonb_build_object('sale_id', v_sale_id, 'sold', true), auth.uid()
  );

  RETURN v_sale_id;
END;
$function$;

COMMENT ON COLUMN public.mill_settings.sell_unpolished_rice IS 'DEPRECATED: whatever is kept in a place Settings allows can be sold';


-- ===== 34_issue_split_across_machines.sql =====
-- One issue from a single source split over several dryers, cookers or boilers, saved
-- together: either every machine gets its load or none does. Several sources into
-- several machines is refused, because nobody could tell which grain went where.
CREATE OR REPLACE FUNCTION public.issue_to_machines(
  p_equipment_type text,
  p_issues jsonb,
  p_process_done text DEFAULT NULL
)
RETURNS uuid[]
LANGUAGE plpgsql
SET search_path TO 'public'
AS $function$
DECLARE
  v_type text := lower(trim(COALESCE(p_equipment_type, '')));
  v_issue jsonb;
  v_ids uuid[] := ARRAY[]::uuid[];
  v_machines integer;
  v_sources integer;
BEGIN
  IF NOT public.is_staff(auth.uid()) THEN
    RAISE EXCEPTION 'Only staff can issue grain';
  END IF;
  IF v_type = 'boiler' THEN
    v_type := 'cooker';
  END IF;
  IF v_type NOT IN ('dryer', 'cooker') THEN
    RAISE EXCEPTION 'Unsupported holding equipment type';
  END IF;
  IF p_issues IS NULL OR jsonb_typeof(p_issues) <> 'array' OR jsonb_array_length(p_issues) = 0 THEN
    RAISE EXCEPTION 'At least one destination is required';
  END IF;

  SELECT count(DISTINCT issue.value->>'equipment_id')
  INTO v_machines
  FROM jsonb_array_elements(p_issues) AS issue;
  IF v_machines <> jsonb_array_length(p_issues) THEN
    RAISE EXCEPTION 'Each destination can be picked only once';
  END IF;

  SELECT count(DISTINCT COALESCE(
    NULLIF(allocation.value->>'source_paddy_silo_id', ''),
    NULLIF(allocation.value->>'source_silo_id', '')))
  INTO v_sources
  FROM jsonb_array_elements(p_issues) AS issue,
       jsonb_array_elements(COALESCE(issue.value->'allocations', '[]'::jsonb)) AS allocation;
  IF v_machines > 1 AND v_sources > 1 THEN
    RAISE EXCEPTION 'Move several sources into one destination, or one source into several destinations, not both at once';
  END IF;

  FOR v_issue IN SELECT value FROM jsonb_array_elements(p_issues)
  LOOP
    v_ids := v_ids || public.create_clean_issue_holding(
      v_type,
      NULLIF(v_issue->>'equipment_id', '')::uuid,
      v_issue->'allocations',
      CASE WHEN v_type = 'dryer' THEN NULL ELSE p_process_done END,
      CASE WHEN v_type = 'dryer' THEN v_issue->'allocations' ELSE NULL END
    );
  END LOOP;
  RETURN v_ids;
END;
$function$;

REVOKE ALL ON FUNCTION public.issue_to_machines(text, jsonb, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.issue_to_machines(text, jsonb, text) TO authenticated, service_role;


-- ===== 35_mill_batches.sql =====
-- One issue from a Mill paddy silo to the mill is one Mill Batch (MB1, MB2, ...), whatever
-- paddy batches and processes went into it. Where the milled rice is stored is chosen when
-- it comes out of the mill, in one place or several. The MB name travels with the stock as
-- its stored batch name (drying_events.issued_group_key), so a place can hold several MBs.

CREATE SEQUENCE IF NOT EXISTS public.mill_batch_seq;

ALTER TABLE public.mill_transfers ADD COLUMN IF NOT EXISTS mb_number integer;
CREATE UNIQUE INDEX IF NOT EXISTS mill_transfers_mb_number_key
  ON public.mill_transfers (mb_number) WHERE mb_number IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS mill_transfers_batch_number_key
  ON public.mill_transfers (batch_number);

-- Every lot of paddy that went into a Mill Batch, for its reports.
CREATE TABLE public.mill_batch_sources (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  mill_transfer_id uuid NOT NULL REFERENCES public.mill_transfers(id) ON DELETE CASCADE,
  quantity numeric NOT NULL CHECK (quantity > 0),
  batch_name text,
  variety text,
  process text,
  process_done text,
  lot_number text,
  paddy_batch_id uuid REFERENCES public.paddy_batches(id) ON DELETE SET NULL,
  paddy_issued_for_production_id uuid REFERENCES public.paddy_issued_for_production(id) ON DELETE SET NULL,
  plant_batch_id uuid REFERENCES public.plant_batches(id) ON DELETE SET NULL,
  dried_plant_batch_id uuid REFERENCES public.dried_plant_batches(id) ON DELETE SET NULL,
  cooked_plant_batch_id uuid REFERENCES public.cooked_plant_batches(id) ON DELETE SET NULL,
  source_event_id uuid REFERENCES public.drying_events(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX mill_batch_sources_mill_transfer_id_idx ON public.mill_batch_sources (mill_transfer_id);
CREATE INDEX mill_batch_sources_paddy_batch_id_idx ON public.mill_batch_sources (paddy_batch_id);
CREATE INDEX mill_batch_sources_issue_id_idx ON public.mill_batch_sources (paddy_issued_for_production_id);
CREATE INDEX mill_batch_sources_plant_batch_id_idx ON public.mill_batch_sources (plant_batch_id);
CREATE INDEX mill_batch_sources_dried_id_idx ON public.mill_batch_sources (dried_plant_batch_id);
CREATE INDEX mill_batch_sources_cooked_id_idx ON public.mill_batch_sources (cooked_plant_batch_id);
CREATE INDEX mill_batch_sources_source_event_id_idx ON public.mill_batch_sources (source_event_id);
GRANT SELECT ON public.mill_batch_sources TO authenticated;
GRANT ALL ON public.mill_batch_sources TO service_role;
ALTER TABLE public.mill_batch_sources ENABLE ROW LEVEL SECURITY;
CREATE POLICY mill_batch_sources_staff_read ON public.mill_batch_sources
  FOR SELECT TO authenticated USING ((SELECT public.is_staff((SELECT auth.uid()))));

-- Where the rice of a Mill Batch was stored when it came out of the mill.
CREATE TABLE public.mill_batch_destinations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  mill_transfer_id uuid NOT NULL REFERENCES public.mill_transfers(id) ON DELETE CASCADE,
  storage_place_id uuid NOT NULL REFERENCES public.storage_places(id) ON DELETE RESTRICT,
  quantity numeric NOT NULL CHECK (quantity > 0),
  arrival_event_id uuid REFERENCES public.drying_events(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX mill_batch_destinations_mill_transfer_id_idx ON public.mill_batch_destinations (mill_transfer_id);
CREATE INDEX mill_batch_destinations_storage_place_id_idx ON public.mill_batch_destinations (storage_place_id);
CREATE INDEX mill_batch_destinations_arrival_event_id_idx ON public.mill_batch_destinations (arrival_event_id);
GRANT SELECT ON public.mill_batch_destinations TO authenticated;
GRANT ALL ON public.mill_batch_destinations TO service_role;
ALTER TABLE public.mill_batch_destinations ENABLE ROW LEVEL SECURITY;
CREATE POLICY mill_batch_destinations_staff_read ON public.mill_batch_destinations
  FOR SELECT TO authenticated USING ((SELECT public.is_staff((SELECT auth.uid()))));

-- Issue to mill: the lots taken out of one Mill paddy silo become one Mill Batch.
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
      unloading_qty = v_total
  WHERE id = p_source_silo_id;

  INSERT INTO public.storage_activity_events(
    physical_place_id, event_type, workflow_type, workflow_id, quantity, unit,
    source_place_id, destination_place_id, event_at, metadata, created_by
  ) VALUES (
    p_source_silo_id, 'unloading_started', 'issue_to_mill', v_transfer_id, v_total, 'qtl',
    p_source_silo_id, NULL, v_event_at,
    jsonb_build_object('destination_name', 'To Mill', 'batch_name', v_name), auth.uid()
  );
  RETURN v_transfer_id;
END;
$function$;
REVOKE ALL ON FUNCTION public.issue_mill_batch(uuid, jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.issue_mill_batch(uuid, jsonb) TO authenticated, service_role;

-- Out of the mill: the rice of one Mill Batch is stored in the places chosen now.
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
    IF v_place.capacity IS NOT NULL AND COALESCE(v_place.quantity, 0) + v_qty > v_place.capacity + 0.0001 THEN
      RAISE EXCEPTION '% does not have enough room left', v_place.name;
    END IF;

    -- Arrived from the mill; the MB name is the stored batch name and stays with the stock.
    INSERT INTO public.drying_events(
      paddy_silo_id, unload_silo_id, qty, status, created_at, unloaded_at,
      process, variety, process_done, issued_group_key,
      plant_batch_id, dried_plant_batch_id, cooked_plant_batch_id, paddy_issued_for_production_id,
      rice_stage
    ) VALUES (
      NULL, v_place.id, v_qty, 'unloaded', v_event_at, v_event_at,
      v_transfer.process, NULLIF(v_transfer.variety, '—'), v_main.process_done, v_transfer.batch_number,
      v_main.plant_batch_id, v_main.dried_plant_batch_id, v_main.cooked_plant_batch_id,
      v_transfer.paddy_issued_for_production_id, 'unpolished'
    ) RETURNING id INTO v_event_id;

    IF v_place.type IN ('godown', 'godown_silos') THEN
      INSERT INTO public.godown_lot_inventory (godown_id, lot_number, quantity_qtl)
      VALUES (v_place.id, v_transfer.batch_number, v_qty)
      ON CONFLICT (godown_id, lot_number) DO UPDATE
      SET quantity_qtl = godown_lot_inventory.quantity_qtl + EXCLUDED.quantity_qtl,
          updated_at = v_event_at;
    END IF;

    -- Into a dryer, cooker or boiler it arrives as a load that machine can start.
    IF v_place.type IN ('dryer', 'cooker', 'boiler') THEN
      PERFORM public.receive_into_machine(
        v_place.id, v_qty, v_transfer.source_silo_id,
        CASE WHEN v_main.cooked_plant_batch_id IS NOT NULL THEN 'cooked_plant_batch'
             WHEN v_main.dried_plant_batch_id IS NOT NULL THEN 'dried_plant_batch'
             ELSE 'paddy_batch' END,
        COALESCE(v_main.cooked_plant_batch_id, v_main.dried_plant_batch_id, v_transfer.paddy_batch_id),
        v_event_at
      );
    END IF;

    UPDATE public.storage_places
    SET quantity = COALESCE(quantity, 0) + v_qty, loaded_at = v_event_at
    WHERE id = v_place.id;

    INSERT INTO public.mill_batch_destinations(mill_transfer_id, storage_place_id, quantity, arrival_event_id, created_at)
    VALUES (p_mill_transfer_id, v_place.id, v_qty, v_event_id, v_event_at);

    INSERT INTO public.storage_activity_events(
      physical_place_id, event_type, workflow_type, workflow_id, quantity, unit,
      source_place_id, destination_place_id, event_at, metadata, created_by
    ) VALUES (
      v_place.id, 'loaded', 'issue_to_mill', p_mill_transfer_id, v_qty, 'qtl',
      v_transfer.source_silo_id, v_place.id, v_event_at,
      jsonb_build_object('source_name', 'Mill', 'batch_name', v_transfer.batch_number,
        'variety', v_transfer.variety, 'process', v_transfer.process), auth.uid()
    );
  END LOOP;

  UPDATE public.mill_transfers SET status = 'completed', completed_at = v_event_at WHERE id = p_mill_transfer_id;
  UPDATE public.storage_places SET activity_status = 'holding', unloading_qty = 0 WHERE id = v_transfer.source_silo_id;
  INSERT INTO public.storage_activity_events(
    physical_place_id, event_type, workflow_type, workflow_id, quantity, unit,
    source_place_id, destination_place_id, event_at, metadata, created_by
  ) VALUES (
    v_transfer.source_silo_id, 'unloaded', 'issue_to_mill', p_mill_transfer_id, v_transfer.quantity, 'qtl',
    v_transfer.source_silo_id, NULL, v_event_at,
    jsonb_build_object('destination_name', 'Mill', 'batch_name', v_transfer.batch_number,
      'variety', v_transfer.variety, 'process', v_transfer.process), auth.uid()
  );
  RETURN true;
END;
$function$;
REVOKE ALL ON FUNCTION public.complete_mill_batch(uuid, jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.complete_mill_batch(uuid, jsonb) TO authenticated, service_role;

COMMENT ON FUNCTION public.issue_to_mill(uuid, uuid) IS 'DEPRECATED: replaced by issue_mill_batch';
COMMENT ON FUNCTION public.complete_mill_transfer(uuid) IS 'DEPRECATED: replaced by complete_mill_batch';

-- A process stored on a Mill Batch source counts as in use.
CREATE OR REPLACE FUNCTION public.mill_process_usage()
 RETURNS TABLE(process_key text, record_count bigint)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  WITH stored AS (
    SELECT process AS v FROM public.paddy_batches
    UNION ALL SELECT process FROM public.paddy_issued_for_production
    UNION ALL SELECT process FROM public.plant_batches
    UNION ALL SELECT process FROM public.dried_plant_batches
    UNION ALL SELECT process FROM public.cooked_plant_batches
    UNION ALL SELECT process FROM public.cooker_plant_batches
    UNION ALL SELECT process FROM public.cooker_operations
    UNION ALL SELECT source_process FROM public.cooker_operations
    UNION ALL SELECT process FROM public.drying_events
    UNION ALL SELECT process FROM public.mill_transfers
    UNION ALL SELECT process FROM public.mill_batch_sources
    UNION ALL SELECT process FROM public.polishing_runs
    UNION ALL SELECT process FROM public.production_runs
    UNION ALL SELECT process FROM public.rice_batches
    UNION ALL SELECT loading_process FROM public.storage_places
  ),
  tokens AS (
    SELECT public.mill_process_token(part) AS token
    FROM stored, LATERAL regexp_split_to_table(stored.v, ',') AS part
    WHERE stored.v IS NOT NULL AND trim(part) <> ''
  ),
  counted AS (
    SELECT token, replace(token, ' ', '') AS compact, count(*) AS n FROM tokens GROUP BY token
  )
  SELECT p.process_key,
         COALESCE((
           SELECT sum(c.n) FROM counted AS c
           WHERE c.compact IN (
             SELECT replace(public.mill_process_token(x), ' ', '')
             FROM unnest(ARRAY[p.process_key, p.name] || p.aliases) AS x)
         ), 0)::bigint
  FROM public.mill_processes AS p;
$function$;


-- ===== 36_transfer_adjustments.sql =====

-- Deductions and additions on every transfer: reasons per kind of place (Settings), the
-- entries made on an active batch, and the quantity that arrives after them.

CREATE TABLE public.adjustment_reasons (
  source_type text NOT NULL,
  direction text NOT NULL CHECK (direction IN ('deduct', 'add')),
  reasons text[] NOT NULL DEFAULT '{}',
  updated_by uuid,
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (source_type, direction)
);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.adjustment_reasons TO authenticated;
GRANT ALL ON public.adjustment_reasons TO service_role;
ALTER TABLE public.adjustment_reasons ENABLE ROW LEVEL SECURITY;
CREATE POLICY adjustment_reasons_read_staff ON public.adjustment_reasons FOR SELECT TO authenticated
  USING ((SELECT public.is_staff((SELECT auth.uid()))));
CREATE POLICY adjustment_reasons_insert_settings_tab ON public.adjustment_reasons FOR INSERT TO authenticated
  WITH CHECK (EXISTS (SELECT 1 FROM public.user_tab_permissions p WHERE p.user_id = (SELECT auth.uid()) AND p.tab_path = '/settings'));
CREATE POLICY adjustment_reasons_update_settings_tab ON public.adjustment_reasons FOR UPDATE TO authenticated
  USING (EXISTS (SELECT 1 FROM public.user_tab_permissions p WHERE p.user_id = (SELECT auth.uid()) AND p.tab_path = '/settings'))
  WITH CHECK (EXISTS (SELECT 1 FROM public.user_tab_permissions p WHERE p.user_id = (SELECT auth.uid()) AND p.tab_path = '/settings'));
CREATE POLICY adjustment_reasons_delete_settings_tab ON public.adjustment_reasons FOR DELETE TO authenticated
  USING (EXISTS (SELECT 1 FROM public.user_tab_permissions p WHERE p.user_id = (SELECT auth.uid()) AND p.tab_path = '/settings'));

CREATE TABLE public.transfer_adjustments (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  workflow_type text NOT NULL CHECK (workflow_type IN (
    'issue_to_production', 'issue_to_dryer', 'issue_to_cooker', 'dryer_unload', 'cooker_unload', 'mill', 'storage_transfer')),
  workflow_id uuid NOT NULL,
  destination_place_id uuid NOT NULL,
  source_place_id uuid,
  direction text NOT NULL CHECK (direction IN ('deduct', 'add')),
  reason text NOT NULL CHECK (length(trim(reason)) > 0),
  quantity numeric(12,3) NOT NULL CHECK (quantity > 0),
  base_quantity numeric(12,3),
  received_quantity numeric(12,3),
  status text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft', 'applied')),
  plant_batch_id uuid,
  dried_plant_batch_id uuid,
  cooked_plant_batch_id uuid,
  cooker_operation_id uuid,
  mill_transfer_id uuid,
  paddy_issued_for_production_id uuid,
  created_by uuid,
  created_at timestamptz NOT NULL DEFAULT now(),
  applied_at timestamptz
);
CREATE INDEX transfer_adjustments_workflow_idx ON public.transfer_adjustments (workflow_type, workflow_id, destination_place_id);
CREATE INDEX transfer_adjustments_plant_batch_idx ON public.transfer_adjustments (plant_batch_id);
CREATE INDEX transfer_adjustments_dried_batch_idx ON public.transfer_adjustments (dried_plant_batch_id);
CREATE INDEX transfer_adjustments_cooker_operation_idx ON public.transfer_adjustments (cooker_operation_id);
CREATE INDEX transfer_adjustments_mill_transfer_idx ON public.transfer_adjustments (mill_transfer_id);
CREATE INDEX transfer_adjustments_issue_idx ON public.transfer_adjustments (paddy_issued_for_production_id);
GRANT SELECT ON public.transfer_adjustments TO authenticated;
GRANT ALL ON public.transfer_adjustments TO service_role;
ALTER TABLE public.transfer_adjustments ENABLE ROW LEVEL SECURITY;
CREATE POLICY transfer_adjustments_read_staff ON public.transfer_adjustments FOR SELECT TO authenticated
  USING ((SELECT public.is_staff((SELECT auth.uid()))));

-- The operator's entries for one active transfer, kept until the transfer is completed.
CREATE FUNCTION public.save_transfer_adjustments(p_workflow text, p_workflow_id uuid, p_rows jsonb)
RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $function$
DECLARE
  v_row jsonb;
  v_count integer := 0;
BEGIN
  IF NOT public.is_staff(auth.uid()) THEN
    RAISE EXCEPTION 'Only mill staff can record deductions and additions';
  END IF;
  IF p_workflow_id IS NULL THEN
    RAISE EXCEPTION 'The transfer is missing';
  END IF;
  DELETE FROM public.transfer_adjustments
  WHERE workflow_type = p_workflow AND workflow_id = p_workflow_id AND status = 'draft';
  IF p_rows IS NULL OR jsonb_typeof(p_rows) <> 'array' THEN
    RETURN 0;
  END IF;
  FOR v_row IN SELECT value FROM jsonb_array_elements(p_rows)
  LOOP
    CONTINUE WHEN COALESCE(NULLIF(v_row->>'quantity', '')::numeric, 0) <= 0;
    IF NULLIF(trim(COALESCE(v_row->>'reason', '')), '') IS NULL THEN
      RAISE EXCEPTION 'Every deduction and addition needs a reason';
    END IF;
    INSERT INTO public.transfer_adjustments(
      workflow_type, workflow_id, destination_place_id, direction, reason, quantity, created_by
    ) VALUES (
      p_workflow, p_workflow_id, NULLIF(v_row->>'destination_id', '')::uuid,
      CASE WHEN v_row->>'direction' = 'add' THEN 'add' ELSE 'deduct' END,
      trim(v_row->>'reason'), round(NULLIF(v_row->>'quantity', '')::numeric, 3), auth.uid()
    );
    v_count := v_count + 1;
  END LOOP;
  RETURN v_count;
END;
$function$;
REVOKE ALL ON FUNCTION public.save_transfer_adjustments(text, uuid, jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.save_transfer_adjustments(text, uuid, jsonb) TO authenticated;

-- What arrives in one destination once its saved deductions and additions are applied.
CREATE FUNCTION public.take_transfer_adjustments(
  p_workflow text, p_workflow_id uuid, p_destination uuid, p_quantity numeric, p_links jsonb DEFAULT '{}'::jsonb
) RETURNS numeric LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $function$
DECLARE
  v_delta numeric;
  v_net numeric;
BEGIN
  IF p_workflow_id IS NULL OR p_destination IS NULL THEN
    RETURN p_quantity;
  END IF;
  SELECT COALESCE(SUM(CASE WHEN direction = 'add' THEN quantity ELSE -quantity END), 0) INTO v_delta
  FROM public.transfer_adjustments
  WHERE workflow_type = p_workflow AND workflow_id = p_workflow_id
    AND destination_place_id = p_destination AND status = 'draft';
  v_net := round(COALESCE(p_quantity, 0) + v_delta, 3);
  IF v_delta <> 0 AND v_net <= 0 THEN
    RAISE EXCEPTION 'The deductions cannot take away everything that was moved';
  END IF;
  UPDATE public.transfer_adjustments
  SET status = 'applied', applied_at = now(), base_quantity = p_quantity, received_quantity = v_net,
      source_place_id = NULLIF(p_links->>'source_place_id', '')::uuid,
      plant_batch_id = NULLIF(p_links->>'plant_batch_id', '')::uuid,
      dried_plant_batch_id = NULLIF(p_links->>'dried_plant_batch_id', '')::uuid,
      cooked_plant_batch_id = NULLIF(p_links->>'cooked_plant_batch_id', '')::uuid,
      cooker_operation_id = NULLIF(p_links->>'cooker_operation_id', '')::uuid,
      mill_transfer_id = NULLIF(p_links->>'mill_transfer_id', '')::uuid,
      paddy_issued_for_production_id = NULLIF(p_links->>'paddy_issued_for_production_id', '')::uuid
  WHERE workflow_type = p_workflow AND workflow_id = p_workflow_id
    AND destination_place_id = p_destination AND status = 'draft';
  RETURN v_net;
END;
$function$;
REVOKE ALL ON FUNCTION public.take_transfer_adjustments(text, uuid, uuid, numeric, jsonb) FROM PUBLIC, anon, authenticated;


CREATE OR REPLACE FUNCTION public.complete_unload_batch(p_active_batch_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_active_batch record;
  v_batch public.dried_plant_batches;
  v_dryer_id uuid;
  v_unload_quantity numeric(12,3);
  v_total_allocated numeric(12,3) := 0;
  v_new_unloaded numeric(12,3);
  v_new_remaining numeric(12,3);
  v_allocation record;
  v_target_silo record;
  v_source_issue_id uuid;
  v_plant_batch_id uuid;
  v_batch_process text;
  v_batch_variety text;
  v_event_at timestamptz := now();
  v_net numeric(12,3);
BEGIN
  SELECT * INTO v_active_batch
  FROM public.active_unload_batches
  WHERE id = p_active_batch_id AND status = 'transfer_pending'
  FOR UPDATE;
  IF v_active_batch.id IS NULL THEN
    RAISE EXCEPTION 'Active unload batch not found or already completed';
  END IF;

  SELECT batch.* INTO v_batch
  FROM public.dried_plant_batches AS batch
  WHERE batch.id = v_active_batch.dried_plant_batch_id
  FOR UPDATE;

  v_dryer_id := v_active_batch.dryer_id;
  v_unload_quantity := v_active_batch.unload_quantity;

  SELECT COALESCE(SUM(quantity), 0) INTO v_total_allocated
  FROM public.active_unload_destinations
  WHERE active_unload_batch_id = p_active_batch_id;
  IF ABS(v_total_allocated - v_unload_quantity) > 0.0001 THEN
    RAISE EXCEPTION 'Allocation total (%) does not match unload quantity (%)', v_total_allocated, v_unload_quantity;
  END IF;

  v_new_unloaded := COALESCE(v_batch.unloaded_quantity, 0) + v_total_allocated;
  IF v_new_unloaded > COALESCE(v_batch.total_quantity, 0) + 0.0001 THEN
    RAISE EXCEPTION 'Cannot unload more than the batch holds';
  END IF;
  v_new_remaining := GREATEST(0, COALESCE(v_batch.total_quantity, 0) - v_new_unloaded);

  SELECT source.plant_batch_id INTO v_plant_batch_id
  FROM public.dried_plant_batch_sources AS source
  WHERE source.dried_plant_batch_id = v_batch.id AND source.plant_batch_id IS NOT NULL
  ORDER BY source.created_at, source.id
  LIMIT 1;

  SELECT issue.id INTO v_source_issue_id
  FROM public.dried_plant_batch_sources AS source
  JOIN public.plant_batch_source_allocations AS allocation ON allocation.plant_batch_id = source.plant_batch_id
  JOIN public.paddy_issued_for_production AS issue ON issue.id = allocation.source_issue_id
  WHERE source.dried_plant_batch_id = v_batch.id
  ORDER BY allocation.created_at
  LIMIT 1;

  v_batch_process := NULLIF(trim(COALESCE(v_batch.process, '')), '');
  v_batch_variety := NULLIF(trim(COALESCE(v_batch.variety, '')), '');
  IF v_batch_process IS NULL OR v_batch_variety IS NULL OR v_source_issue_id IS NULL THEN
    SELECT COALESCE(v_source_issue_id, de.paddy_issued_for_production_id),
           COALESCE(v_batch_process, NULLIF(trim(de.process), '')),
           COALESCE(v_batch_variety, NULLIF(trim(de.variety), ''))
    INTO v_source_issue_id, v_batch_process, v_batch_variety
    FROM public.dried_plant_batch_sources dpbs
    JOIN public.drying_events de ON de.plant_batch_id = dpbs.plant_batch_id
    WHERE dpbs.dried_plant_batch_id = v_batch.id
    ORDER BY (de.paddy_issued_for_production_id IS NULL), de.created_at
    LIMIT 1;
  END IF;

  FOR v_allocation IN
    SELECT aud.id, aud.target_silo_id, aud.quantity, aud.lot_number
    FROM public.active_unload_destinations aud
    WHERE aud.active_unload_batch_id = p_active_batch_id
    ORDER BY aud.created_at, aud.id
  LOOP
    -- What arrives after the deductions and additions entered on the active batch.
    v_net := public.take_transfer_adjustments('dryer_unload', p_active_batch_id, v_allocation.target_silo_id, v_allocation.quantity,
      jsonb_build_object('source_place_id', v_dryer_id, 'dried_plant_batch_id', v_batch.id));
    UPDATE public.storage_places
    SET quantity = COALESCE(quantity, 0) + v_net,
        activity_status = 'holding',
        loaded_at = v_event_at,
        loading_qty_qtl = GREATEST(0, COALESCE(loading_qty_qtl, 0) - v_allocation.quantity),
        loading_process = COALESCE(v_batch_process, loading_process),
        loading_variety = COALESCE(v_batch_variety, loading_variety),
        drying_status = 'holding'
    WHERE id = v_allocation.target_silo_id
    RETURNING * INTO v_target_silo;

    IF v_target_silo.type IN ('godown', 'godown_silos') THEN
      INSERT INTO public.godown_lot_inventory (godown_id, lot_number, quantity_qtl)
      VALUES (v_allocation.target_silo_id, COALESCE(v_allocation.lot_number, '—'), v_net)
      ON CONFLICT (godown_id, lot_number) DO UPDATE
      SET quantity_qtl = godown_lot_inventory.quantity_qtl + EXCLUDED.quantity_qtl,
          updated_at = v_event_at;
    END IF;

    -- Movement record the Silos and Plant screens read: dried paddy arrived in this silo.
    INSERT INTO public.drying_events (
      dryer_id, paddy_silo_id, unload_silo_id, qty, status, created_at, unloaded_at,
      paddy_issued_for_production_id, process, variety, plant_batch_id, dried_plant_batch_id
    ) VALUES (
      v_dryer_id, NULL, v_allocation.target_silo_id, v_net, 'unloaded',
      v_event_at, v_event_at, v_source_issue_id, v_batch_process, v_batch_variety,
      v_plant_batch_id, v_batch.id
    );

    -- Into another dryer, a cooker or a boiler: it arrives as a load that machine can start.
    PERFORM public.receive_into_machine(
      v_allocation.target_silo_id, v_net, v_dryer_id, 'dried_plant_batch', v_batch.id, v_event_at
    );
  END LOOP;

  UPDATE public.dried_plant_batches
  SET unloaded_quantity = v_new_unloaded,
      remaining_quantity = v_new_remaining,
      status = CASE WHEN v_new_remaining <= 0 THEN 'completed' ELSE 'active' END,
      transfer_pending_at = NULL,
      transfer_completed_at = v_event_at,
      completed_at = CASE WHEN v_new_remaining <= 0 THEN v_event_at ELSE completed_at END,
      updated_at = v_event_at
  WHERE id = v_batch.id;

  PERFORM public.reconcile_dryer_storage_quantity(v_dryer_id);

  UPDATE public.storage_places AS place
  SET activity_status = 'holding',
      drying_status = 'holding',
      unloading_qty = GREATEST(0, COALESCE(place.unloading_qty, 0) - v_total_allocated),
      loading_process = CASE WHEN COALESCE(place.quantity, 0) <= 0 THEN NULL ELSE place.loading_process END,
      loading_variety = CASE WHEN COALESCE(place.quantity, 0) <= 0 THEN NULL ELSE place.loading_variety END
  WHERE place.id = v_dryer_id;

  UPDATE public.active_unload_batches
  SET status = 'completed', completed_at = v_event_at, updated_at = v_event_at
  WHERE id = p_active_batch_id;

  RETURN true;
END;
$function$

;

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
BEGIN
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
    UPDATE public.storage_places
    SET quantity = COALESCE(quantity, 0) + v_net,
        activity_status = 'holding',
        loading_qty_qtl = GREATEST(0, COALESCE(loading_qty_qtl, 0) - v_dest.quantity),
        loaded_at = v_event_at,
        loading_process = COALESCE(v_operation.process, loading_process),
        loading_variety = COALESCE(v_variety, loading_variety)
    WHERE id = v_dest.target_silo_id;

    INSERT INTO public.storage_activity_events(
      physical_place_id, event_type, workflow_type, workflow_id,
      quantity, unit, source_place_id, destination_place_id, event_at,
      metadata, created_by, processing_load_id, output_batch_id
    ) VALUES (
      v_dest.target_silo_id, 'loaded', 'cooker_unload', p_cooker_operation_id,
      v_dest.quantity, 'qtl', v_operation.cooker_id, v_dest.target_silo_id,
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
      activity_status = 'holding',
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
    v_total, 'qtl', v_operation.cooker_id, v_event_at,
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
    process, variety, plant_batch_id, cooked_plant_batch_id
  )
  SELECT destination.target_silo_id, destination.quantity + COALESCE((
      SELECT SUM(CASE WHEN adjustment.direction = 'add' THEN adjustment.quantity ELSE -adjustment.quantity END)
      FROM public.transfer_adjustments AS adjustment
      WHERE adjustment.workflow_type = 'cooker_unload' AND adjustment.workflow_id = v_unload.id
        AND adjustment.destination_place_id = destination.target_silo_id AND adjustment.status = 'applied'), 0),
    'unloaded', v_event_at, v_event_at,
    v_operation.process, v_variety, v_operation.plant_batch_id, v_unload.cooked_plant_batch_id
  FROM public.cooker_unload_destinations AS destination
  WHERE destination.cooker_unload_batch_id = v_unload.id AND destination.quantity > 0;

  UPDATE public.cooker_operations
  SET status = CASE WHEN COALESCE(v_remaining, 0) <= 0 THEN 'unloaded' ELSE 'completed' END,
      unload_completed_at = v_event_at,
      updated_at = v_event_at
  WHERE id = p_cooker_operation_id;

  RETURN true;
END;
$function$

;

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
    IF v_place.capacity IS NOT NULL AND COALESCE(v_place.quantity, 0) + v_qty > v_place.capacity + 0.0001 THEN
      RAISE EXCEPTION '% does not have enough room left', v_place.name;
    END IF;

    -- What arrives after the deductions and additions entered for this place.
    v_net := public.take_transfer_adjustments('mill', p_mill_transfer_id, v_place.id, v_qty,
      jsonb_build_object('source_place_id', v_transfer.source_silo_id, 'mill_transfer_id', p_mill_transfer_id));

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
      v_place.id, 'loaded', 'issue_to_mill', p_mill_transfer_id, v_net, 'qtl',
      v_transfer.source_silo_id, v_place.id, v_event_at,
      jsonb_build_object('source_name', 'Mill', 'batch_name', v_transfer.batch_number,
        'variety', v_transfer.variety, 'process', v_transfer.process), auth.uid()
    );
  END LOOP;

  UPDATE public.mill_transfers SET status = 'completed', completed_at = v_event_at WHERE id = p_mill_transfer_id;
  UPDATE public.storage_places SET activity_status = 'holding', unloading_qty = 0 WHERE id = v_transfer.source_silo_id;
  INSERT INTO public.storage_activity_events(
    physical_place_id, event_type, workflow_type, workflow_id, quantity, unit,
    source_place_id, destination_place_id, event_at, metadata, created_by
  ) VALUES (
    v_transfer.source_silo_id, 'unloaded', 'issue_to_mill', p_mill_transfer_id, v_transfer.quantity, 'qtl',
    v_transfer.source_silo_id, NULL, v_event_at,
    jsonb_build_object('destination_name', 'Mill', 'batch_name', v_transfer.batch_number,
      'variety', v_transfer.variety, 'process', v_transfer.process), auth.uid()
  );
  RETURN true;
END;
$function$

;

CREATE OR REPLACE FUNCTION public.complete_silo_loading(silo_id uuid, expected_issue_id uuid DEFAULT NULL::uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_issue_id uuid;
  v_qty_qtl numeric := 0;
  v_assigned_qtl numeric := 0;
  v_run record;
  v_type text;
  v_process text;
  v_variety text;
  v_lot text;
  v_machine boolean;
  v_batch_id uuid;
  v_plant_batch_id uuid;
  v_loaded numeric;
BEGIN
  SELECT sp.loading_issue_id, sp.loading_qty_qtl, sp.type, sp.loading_process, sp.loading_variety
  INTO v_issue_id, v_qty_qtl, v_type, v_process, v_variety
  FROM public.storage_places sp
  WHERE sp.id = silo_id
    AND sp.activity_status = 'loading'
    AND (expected_issue_id IS NULL OR sp.loading_issue_id = expected_issue_id)
  FOR UPDATE;

  IF NOT FOUND THEN
    RETURN;
  END IF;
  v_machine := v_type IN ('dryer', 'cooker', 'boiler');
  -- What was sent, and what arrives after the deductions and additions entered on the loading card.
  v_loaded := v_qty_qtl;
  IF COALESCE(v_qty_qtl, 0) > 0 AND v_issue_id IS NOT NULL THEN
    v_qty_qtl := public.take_transfer_adjustments('issue_to_production', v_issue_id, silo_id, v_qty_qtl,
      jsonb_build_object('paddy_issued_for_production_id', v_issue_id));
  END IF;

  UPDATE public.storage_places sp
  SET activity_status = 'holding',
      loaded_at = now(),
      loading_completed_by = auth.uid()
  WHERE sp.id = silo_id
    AND sp.activity_status = 'loading'
    AND (expected_issue_id IS NULL OR sp.loading_issue_id = expected_issue_id);

  IF v_qty_qtl IS NOT NULL AND v_qty_qtl > 0 THEN
    UPDATE public.storage_places sp
    SET quantity = COALESCE(sp.quantity, (
          SELECT SUM(lot.quantity_qtl) FROM public.godown_lot_inventory AS lot WHERE lot.godown_id = sp.id
        ), 0) + CASE WHEN v_machine THEN 0 ELSE v_qty_qtl END,
        loading_qty_qtl = NULL,
        loading_issue_id = NULL,
        loading_batti_id = NULL,
        loading_process = NULL,
        loading_variety = NULL,
        loading_started_at = NULL,
        loading_started_by = NULL
    WHERE sp.id = silo_id
      AND sp.activity_status = 'holding'
      AND (expected_issue_id IS NULL OR sp.loading_issue_id = expected_issue_id OR sp.loading_issue_id IS NULL);
  ELSE
    UPDATE public.storage_places sp
    SET loading_qty_qtl = NULL,
        loading_issue_id = NULL,
        loading_batti_id = NULL,
        loading_process = NULL,
        loading_variety = NULL,
        loading_started_at = NULL,
        loading_started_by = NULL
    WHERE sp.id = silo_id
      AND sp.activity_status = 'holding';
  END IF;

  -- A paddy silo reads its lots from the issue's production records. Any other kind of
  -- container gets an arrival in the movement record instead, like every other load into it.
  IF v_machine THEN
    -- A dryer, cooker or boiler does not store the paddy: it arrives as a load that the
    -- machine can start in Plant, like an unload from another machine.
    UPDATE public.storage_places SET activity_status = NULL WHERE id = silo_id;
    IF COALESCE(v_qty_qtl, 0) > 0 THEN
      SELECT issue.batch_id INTO v_batch_id
      FROM public.paddy_issued_for_production AS issue WHERE issue.id = v_issue_id;
      v_plant_batch_id := gen_random_uuid();
      INSERT INTO public.plant_batches(
        id, drying_session_id, plant_batch_number, originating_issue_id,
        source_batch_type, source_batch_id, issued_quantity, lifecycle_version
      ) VALUES (
        v_plant_batch_id, 'clean-issue-' || gen_random_uuid()::text, nextval('public.plant_batch_seq'),
        v_issue_id, 'paddy_batch', v_batch_id, v_qty_qtl, 'clean_v1'
      );
      IF v_type = 'dryer' THEN
        INSERT INTO public.dryer_holding_entries(dryer_id, plant_batch_id, quantity, status, entered_at, transferred_at)
        VALUES (silo_id, v_plant_batch_id, v_qty_qtl, 'open', now(), now());
      ELSE
        INSERT INTO public.cooker_holding_entries(cooker_id, plant_batch_id, quantity, status, entered_at, transferred_at)
        VALUES (silo_id, v_plant_batch_id, v_qty_qtl, 'open', now(), now());
      END IF;
      INSERT INTO public.plant_batch_source_allocations(
        plant_batch_id, source_silo_id, source_batch_type, source_batch_id, source_issue_id, quantity
      ) VALUES (
        v_plant_batch_id, NULL, 'paddy_batch', v_batch_id, v_issue_id, v_qty_qtl
      );
    END IF;
  ELSIF v_type IS DISTINCT FROM 'paddy_silo' AND COALESCE(v_qty_qtl, 0) > 0 THEN
    INSERT INTO public.drying_events(
      unload_silo_id, qty, status, created_at, unloaded_at, process, variety,
      paddy_issued_for_production_id
    ) VALUES (
      silo_id, v_qty_qtl, 'unloaded', now(), now(),
      NULLIF(trim(COALESCE(v_process, '')), ''), NULLIF(trim(COALESCE(v_variety, '')), ''),
      v_issue_id
    );
    IF v_type IN ('godown', 'godown_silos') THEN
      SELECT NULLIF(trim(intake.lot_number), '') INTO v_lot
      FROM public.paddy_issued_for_production AS issue
      JOIN public.paddy_intakes AS intake ON intake.batch_id = issue.batch_id
      WHERE issue.id = v_issue_id AND NULLIF(trim(intake.lot_number), '') IS NOT NULL
      LIMIT 1;
      INSERT INTO public.godown_lot_inventory (godown_id, lot_number, quantity_qtl)
      VALUES (silo_id, COALESCE(v_lot, '—'), v_qty_qtl)
      ON CONFLICT (godown_id, lot_number) DO UPDATE
      SET quantity_qtl = godown_lot_inventory.quantity_qtl + EXCLUDED.quantity_qtl,
          updated_at = now();
    END IF;
  END IF;

  IF v_issue_id IS NOT NULL AND v_type = 'paddy_silo' THEN
    -- What this issue already has on this silo counts first, so records meant for another
    -- container are not pulled in.
    SELECT COALESCE(SUM(pr.paddy_used_qtl), 0) INTO v_assigned_qtl
    FROM public.production_runs pr
    WHERE pr.paddy_issued_for_production_id = v_issue_id AND pr.paddy_silo_id = silo_id;
    FOR v_run IN
      SELECT pr.id, pr.paddy_used_qtl
      FROM public.production_runs pr
      WHERE pr.paddy_issued_for_production_id = v_issue_id
        AND pr.paddy_silo_id IS NULL
      ORDER BY pr.created_at
    LOOP
      EXIT WHEN v_assigned_qtl >= COALESCE(v_loaded, 0);
      UPDATE public.production_runs pr
      SET paddy_silo_id = silo_id
      WHERE pr.id = v_run.id;
      v_assigned_qtl := v_assigned_qtl + COALESCE(v_run.paddy_used_qtl, 0);
    END LOOP;
    -- A paddy silo counts the issue's production records, so the difference is its own movement.
    IF v_qty_qtl < v_loaded THEN
      INSERT INTO public.drying_events(paddy_silo_id, qty, status, created_at, unloaded_at, process, variety, paddy_issued_for_production_id)
      VALUES (silo_id, v_loaded - v_qty_qtl, 'unloaded', now(), now(),
        NULLIF(trim(COALESCE(v_process, '')), ''), NULLIF(trim(COALESCE(v_variety, '')), ''), v_issue_id);
    ELSIF v_qty_qtl > v_loaded THEN
      INSERT INTO public.drying_events(unload_silo_id, qty, status, created_at, unloaded_at, process, variety, paddy_issued_for_production_id)
      VALUES (silo_id, v_qty_qtl - v_loaded, 'unloaded', now(), now(),
        NULLIF(trim(COALESCE(v_process, '')), ''), NULLIF(trim(COALESCE(v_variety, '')), ''), v_issue_id);
    END IF;
  END IF;
END;
$function$

;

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
      v_allocation.quantity, 'qtl', v_allocation.source_silo_id, v_holding.dryer_id, v_event_at,
      jsonb_build_object('plant_batch_id', v_holding.plant_batch_id, 'holding_entry_id', v_holding.id,
        'process', v_plant_batch.process, 'variety', v_plant_batch.variety, 'lifecycle_version', 'clean_v1'),
      auth.uid(), v_holding.plant_batch_id
    ),
    (
      v_holding.dryer_id, 'loaded', 'issue_to_dryer', v_holding.id,
      v_allocation.quantity, 'qtl', v_allocation.source_silo_id, v_holding.dryer_id, v_event_at,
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
$function$

;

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
      v_allocation.quantity, 'qtl', v_allocation.source_silo_id, v_holding.cooker_id, v_event_at,
      jsonb_build_object('plant_batch_id', v_holding.plant_batch_id, 'holding_entry_id', v_holding.id,
        'process', v_plant_batch.process, 'variety', v_plant_batch.variety, 'lifecycle_version', 'clean_v1'),
      auth.uid(), v_holding.plant_batch_id
    ),
    (
      v_holding.cooker_id, 'loaded', 'cooker_load', v_holding.id,
      v_allocation.quantity, 'qtl', v_allocation.source_silo_id, v_holding.cooker_id, v_event_at,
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
$function$

;

DROP FUNCTION public.move_stock_between_storage(uuid, uuid, jsonb, text);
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
  IF v_destination.capacity IS NOT NULL
     AND COALESCE(v_destination.quantity, 0) + v_net > v_destination.capacity + 0.0001 THEN
    RAISE EXCEPTION '% does not have enough room left', v_destination.name;
  END IF;

  FOR v_lot IN SELECT value FROM jsonb_array_elements(p_lots)
  LOOP
    v_qty := COALESCE(NULLIF(v_lot->>'quantity', '')::numeric, 0);
    CONTINUE WHEN v_qty <= 0;

    v_first := COALESCE(v_first, v_lot);
    v_arrived := v_qty;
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
      v_arrived := round(v_qty * v_net / v_total, 3);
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
  (p_source_id, 'unloaded', 'storage_transfer', v_event_id, v_total, 'qtl',
    p_source_id, p_destination_id, v_event_at,
    jsonb_strip_nulls(jsonb_build_object('remarks', NULLIF(trim(COALESCE(p_remarks, '')), ''))), auth.uid()),
  (p_destination_id, 'loaded', 'storage_transfer', v_event_id, v_net, 'qtl',
    p_source_id, p_destination_id, v_event_at,
    jsonb_strip_nulls(jsonb_build_object('remarks', NULLIF(trim(COALESCE(p_remarks, '')), ''))), auth.uid());

  RETURN v_total;
END;
$function$

;
REVOKE ALL ON FUNCTION public.move_stock_between_storage(uuid, uuid, jsonb, text, jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.move_stock_between_storage(uuid, uuid, jsonb, text, jsonb) TO authenticated;

CREATE OR REPLACE FUNCTION public.batch_history_stages(p_batch_id uuid, p_depth integer DEFAULT 0)
 RETURNS SETOF jsonb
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
  IF p_batch_id IS NULL OR p_depth > 8 THEN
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

    RETURN NEXT jsonb_build_object(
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

      RETURN NEXT jsonb_build_object(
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

  FOREACH v_source IN ARRAY v_sources
  LOOP
    CONTINUE WHEN v_source IS NULL OR v_source = p_batch_id;
    RETURN QUERY SELECT s FROM public.batch_history_stages(v_source, p_depth + 1) AS s;
  END LOOP;
END;
$function$

;


-- ===== rebuilt/02_after_transfers.sql =====
-- Pieces the app uses that the repository's SQL files do not define, rebuilt from the
-- app's code and its type list. Applied after the transfer files they build on.

-- Every stage a batch has been through, nearest first, as one list.
CREATE OR REPLACE FUNCTION public.batch_history(p_batch_id uuid)
RETURNS jsonb
LANGUAGE sql
STABLE
SET search_path TO 'public'
AS $$
  SELECT COALESCE(jsonb_agg(stage ORDER BY (stage->>'depth')::int, stage->>'started_at', stage->>'stage_id'), '[]'::jsonb)
  FROM (
    SELECT DISTINCT ON (s->>'stage_id') s AS stage
    FROM public.batch_history_stages(p_batch_id, 0) AS s
    ORDER BY s->>'stage_id', (s->>'depth')::int
  ) AS stages
$$;
REVOKE ALL ON FUNCTION public.batch_history(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.batch_history(uuid) TO authenticated, service_role;

-- Drying, boiling and steaming time so far for several batches at once.
CREATE OR REPLACE FUNCTION public.batch_process_summary(p_batch_ids uuid[])
RETURNS TABLE(batch_id uuid, dry_seconds bigint, boil_seconds bigint, steam_seconds bigint)
LANGUAGE sql
STABLE
SET search_path TO 'public'
AS $$
  SELECT ids.id, t.dry_seconds, t.boil_seconds, t.steam_seconds
  FROM (SELECT DISTINCT unnest(COALESCE(p_batch_ids, '{}'::uuid[])) AS id) AS ids,
       LATERAL public.batch_process_seconds(ids.id, 0) AS t
  WHERE ids.id IS NOT NULL
$$;
REVOKE ALL ON FUNCTION public.batch_process_summary(uuid[]) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.batch_process_summary(uuid[]) TO authenticated, service_role;

-- A batch and every batch it was made from. Follows the same sources as batch_history_stages.
CREATE OR REPLACE FUNCTION public.batch_lineage_ids(p_batch_id uuid, p_depth integer DEFAULT 0)
RETURNS uuid[]
LANGUAGE plpgsql
STABLE
SET search_path TO 'public'
AS $function$
DECLARE
  v_ids uuid[] := ARRAY[]::uuid[];
  v_sources uuid[] := ARRAY[]::uuid[];
  v_source uuid;
  v_operation uuid;
BEGIN
  IF p_batch_id IS NULL OR p_depth > 8 THEN
    RETURN v_ids;
  END IF;
  v_ids := ARRAY[p_batch_id];

  IF EXISTS (SELECT 1 FROM public.dried_plant_batches AS d WHERE d.id = p_batch_id) THEN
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
      -- One cooker load is known by its own id and by the ids of its cooking batches.
      v_ids := v_ids || v_operation
        || COALESCE((SELECT array_agg(c.id) FROM public.cooked_plant_batches AS c WHERE c.cooker_operation_id = v_operation), ARRAY[]::uuid[])
        || COALESCE((SELECT array_agg(c.id) FROM public.cooker_plant_batches AS c WHERE c.cooker_operation_id = v_operation), ARRAY[]::uuid[]);
      SELECT COALESCE(array_agg(DISTINCT COALESCE(s.plant_batch_id, s.dried_plant_batch_id)), ARRAY[]::uuid[])
      INTO v_sources
      FROM public.cooker_operation_sources AS s
      WHERE s.cooker_operation_id = v_operation
        AND COALESCE(s.plant_batch_id, s.dried_plant_batch_id) IS NOT NULL;
    END IF;
  END IF;

  FOREACH v_source IN ARRAY v_sources
  LOOP
    CONTINUE WHEN v_source IS NULL OR v_source = ANY (v_ids);
    v_ids := v_ids || public.batch_lineage_ids(v_source, p_depth + 1);
  END LOOP;

  RETURN ARRAY(SELECT DISTINCT x FROM unnest(v_ids) AS x WHERE x IS NOT NULL);
END;
$function$;
REVOKE ALL ON FUNCTION public.batch_lineage_ids(uuid, integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.batch_lineage_ids(uuid, integer) TO authenticated, service_role;

-- Which of these batches had their route warnings turned off, at this stage or an earlier one.
CREATE OR REPLACE FUNCTION public.route_muted_batches(p_batch_ids uuid[])
RETURNS uuid[]
LANGUAGE sql
STABLE
SET search_path TO 'public'
AS $$
  SELECT COALESCE(array_agg(ids.id), ARRAY[]::uuid[])
  FROM (SELECT DISTINCT unnest(COALESCE(p_batch_ids, '{}'::uuid[])) AS id) AS ids
  WHERE ids.id IS NOT NULL
    AND EXISTS (
      SELECT 1 FROM public.route_departure_events AS e
      WHERE e.muted AND e.batch_ids && public.batch_lineage_ids(ids.id, 0))
$$;
REVOKE ALL ON FUNCTION public.route_muted_batches(uuid[]) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.route_muted_batches(uuid[]) TO authenticated, service_role;

-- A process that records already carry keeps its key and cannot be deleted.
CREATE OR REPLACE FUNCTION public.mill_processes_guard_in_use()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_count bigint;
BEGIN
  IF TG_OP = 'UPDATE' AND NEW.process_key IS NOT DISTINCT FROM OLD.process_key THEN
    RETURN NEW;
  END IF;
  SELECT u.record_count INTO v_count FROM public.mill_process_usage() AS u WHERE u.process_key = OLD.process_key;
  IF COALESCE(v_count, 0) > 0 THEN
    RAISE EXCEPTION 'This process is used on % records and cannot be removed', v_count;
  END IF;
  IF TG_OP = 'DELETE' THEN
    RETURN OLD;
  END IF;
  RETURN NEW;
END;
$function$;
REVOKE ALL ON FUNCTION public.mill_processes_guard_in_use() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS mill_processes_guard_in_use ON public.mill_processes;
CREATE TRIGGER mill_processes_guard_in_use
  BEFORE UPDATE OR DELETE ON public.mill_processes
  FOR EACH ROW EXECUTE FUNCTION public.mill_processes_guard_in_use();


-- ===== rebuilt/03_issue_to_unload_number.sql =====
CREATE SEQUENCE IF NOT EXISTS public.issue_to_unload_seq;
GRANT USAGE, SELECT ON SEQUENCE public.issue_to_unload_seq TO authenticated, service_role;

ALTER TABLE public.paddy_intakes
  ADD COLUMN IF NOT EXISTS issue_number bigint NOT NULL DEFAULT nextval('public.issue_to_unload_seq');

CREATE UNIQUE INDEX IF NOT EXISTS paddy_intakes_issue_number_key ON public.paddy_intakes (issue_number);

-- Reserves the next Issue to Unload number for a New Paddy Intake box; a number is never handed out twice.
CREATE OR REPLACE FUNCTION public.next_issue_to_unload_number()
RETURNS bigint
LANGUAGE sql
SET search_path TO 'public'
AS $$
  SELECT nextval('public.issue_to_unload_seq')
$$;
REVOKE ALL ON FUNCTION public.next_issue_to_unload_number() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.next_issue_to_unload_number() TO authenticated, service_role;
-- Tells a New Paddy Intake box which Issue to Unload number comes next, without using it up.
CREATE OR REPLACE FUNCTION public.peek_issue_to_unload_number()
RETURNS bigint
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO 'public'
AS $$
  SELECT CASE WHEN is_called THEN last_value + 1 ELSE last_value END FROM public.issue_to_unload_seq
$$;
REVOKE ALL ON FUNCTION public.peek_issue_to_unload_number() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.peek_issue_to_unload_number() TO authenticated, service_role;

-- A truck saved with the number its box showed moves the counter past that number.
CREATE OR REPLACE FUNCTION public.advance_issue_to_unload_seq()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $$
DECLARE
  v_last bigint;
  v_called boolean;
BEGIN
  SELECT last_value, is_called INTO v_last, v_called FROM public.issue_to_unload_seq;
  IF NEW.issue_number IS NOT NULL AND (NOT v_called OR NEW.issue_number > v_last) THEN
    PERFORM setval('public.issue_to_unload_seq', NEW.issue_number, true);
  END IF;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.advance_issue_to_unload_seq() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS paddy_intakes_advance_issue_number ON public.paddy_intakes;
CREATE TRIGGER paddy_intakes_advance_issue_number
  AFTER INSERT ON public.paddy_intakes
  FOR EACH ROW EXECUTE FUNCTION public.advance_issue_to_unload_seq();

COMMENT ON FUNCTION public.next_issue_to_unload_number() IS 'DEPRECATED: replaced by peek_issue_to_unload_number; numbers are used up only when a truck is issued';

-- Numbers handed to boxes that were never issued are given back.
SELECT setval('public.issue_to_unload_seq', GREATEST((SELECT COALESCE(MAX(issue_number), 0) FROM public.paddy_intakes), 1), (SELECT COUNT(*) > 0 FROM public.paddy_intakes));

-- ===== ../../security/staff_only_access.sql =====
-- Shared mill records are for staff (accounts the Owner gave a role), not for every signed-in account.
ALTER POLICY active_unload_batches_auth_read ON public.active_unload_batches USING ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY active_unload_batches_auth_write ON public.active_unload_batches USING ((SELECT public.is_staff((SELECT auth.uid())))) WITH CHECK ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY active_unload_destinations_auth_read ON public.active_unload_destinations USING ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY active_unload_destinations_auth_write ON public.active_unload_destinations USING ((SELECT public.is_staff((SELECT auth.uid())))) WITH CHECK ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY analysis_records_insert_auth ON public.analysis_records WITH CHECK ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY analysis_records_select_auth ON public.analysis_records USING ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY analysis_records_update_auth ON public.analysis_records USING ((SELECT public.is_staff((SELECT auth.uid())))) WITH CHECK ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY batch_audit_log_read_all ON public.batch_audit_log USING ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY batch_audit_log_write_all ON public.batch_audit_log USING ((SELECT public.is_staff((SELECT auth.uid())))) WITH CHECK ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY collections_read_all ON public.collections USING ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY collections_write_all ON public.collections USING ((SELECT public.is_staff((SELECT auth.uid())))) WITH CHECK ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY cooked_plant_batch_sources_auth_read ON public.cooked_plant_batch_sources USING ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY cooked_batches_auth_read ON public.cooked_plant_batches USING ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY cooker_analysis_auth_insert ON public.cooker_analysis_records WITH CHECK ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY cooker_analysis_auth_read ON public.cooker_analysis_records USING ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY cooker_holding_entries_auth_all ON public.cooker_holding_entries USING ((SELECT public.is_staff((SELECT auth.uid())))) WITH CHECK ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY cooker_operation_destinations_auth_read ON public.cooker_operation_destinations USING ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY cooker_operation_sources_auth_read ON public.cooker_operation_sources USING ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY cooker_operations_auth_read ON public.cooker_operations USING ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY cooker_plant_batches_auth_read ON public.cooker_plant_batches USING ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY cooker_runs_auth_read ON public.cooker_runs USING ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY cooker_unload_batches_auth_read ON public.cooker_unload_batches USING ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY cooker_unload_destinations_auth_read ON public.cooker_unload_destinations USING ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY customers_read_all ON public.customers USING ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY customers_write_all ON public.customers USING ((SELECT public.is_staff((SELECT auth.uid())))) WITH CHECK ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY dried_plant_batch_sources_auth_read ON public.dried_plant_batch_sources USING ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY dried_plant_batch_sources_auth_write ON public.dried_plant_batch_sources USING ((SELECT public.is_staff((SELECT auth.uid())))) WITH CHECK ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY dried_plant_batches_auth_read ON public.dried_plant_batches USING ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY dried_plant_batches_auth_write ON public.dried_plant_batches USING ((SELECT public.is_staff((SELECT auth.uid())))) WITH CHECK ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY dryer_holding_entries_auth_all ON public.dryer_holding_entries USING ((SELECT public.is_staff((SELECT auth.uid())))) WITH CHECK ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY dryer_runs_auth_read ON public.dryer_runs USING ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY dryer_runs_auth_write ON public.dryer_runs USING ((SELECT public.is_staff((SELECT auth.uid())))) WITH CHECK ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY dryer_source_allocations_auth_all ON public.dryer_source_allocations USING ((SELECT public.is_staff((SELECT auth.uid())))) WITH CHECK ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY drying_events_auth_read ON public.drying_events USING ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY drying_events_auth_write ON public.drying_events USING ((SELECT public.is_staff((SELECT auth.uid())))) WITH CHECK ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY expenses_read_all ON public.expenses USING ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY expenses_write_all ON public.expenses USING ((SELECT public.is_staff((SELECT auth.uid())))) WITH CHECK ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY "Allow authenticated users to manage godown lot inventory" ON public.godown_lot_inventory USING ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY "Allow authenticated users to view godown lot inventory" ON public.godown_lot_inventory USING ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY godown_lots_auth_all ON public.godown_lots USING ((SELECT public.is_staff((SELECT auth.uid())))) WITH CHECK ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY govt_agencies_read_all ON public.govt_agencies USING ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY govt_agencies_write_all ON public.govt_agencies USING ((SELECT public.is_staff((SELECT auth.uid())))) WITH CHECK ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY govt_obligations_read_all ON public.govt_obligations USING ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY govt_obligations_write_all ON public.govt_obligations USING ((SELECT public.is_staff((SELECT auth.uid())))) WITH CHECK ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY holding_movements_auth_all ON public.holding_movements USING ((SELECT public.is_staff((SELECT auth.uid())))) WITH CHECK ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY holdings_auth_all ON public.holdings USING ((SELECT public.is_staff((SELECT auth.uid())))) WITH CHECK ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY input_batch_timeline_auth_all ON public.input_batch_timeline USING ((SELECT public.is_staff((SELECT auth.uid())))) WITH CHECK ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY interest_calculations_auth_all ON public.interest_calculations USING ((SELECT public.is_staff((SELECT auth.uid())))) WITH CHECK ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY inventory_read_all ON public.inventory USING ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY inventory_write_all ON public.inventory USING ((SELECT public.is_staff((SELECT auth.uid())))) WITH CHECK ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY loans_auth_all ON public.loans USING ((SELECT public.is_staff((SELECT auth.uid())))) WITH CHECK ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY mill_analysis_auth_read ON public.mill_analysis_records USING ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY ms_read_all ON public.mill_settings USING ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY mill_transfers_auth_read ON public.mill_transfers USING ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY paddy_batches_read_all ON public.paddy_batches USING ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY paddy_batches_write_all ON public.paddy_batches USING ((SELECT public.is_staff((SELECT auth.uid())))) WITH CHECK ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY paddy_intakes_read_all ON public.paddy_intakes USING ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY paddy_intakes_write_all ON public.paddy_intakes USING ((SELECT public.is_staff((SELECT auth.uid())))) WITH CHECK ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY issued_paddy_create ON public.paddy_issued_for_production WITH CHECK ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY issued_paddy_delete ON public.paddy_issued_for_production USING ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY issued_paddy_read ON public.paddy_issued_for_production USING ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY issued_paddy_update ON public.paddy_issued_for_production USING ((SELECT public.is_staff((SELECT auth.uid())))) WITH CHECK ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY paddy_issue_delete_actions_auth_all ON public.paddy_issued_for_production_delete_actions USING ((SELECT public.is_staff((SELECT auth.uid())))) WITH CHECK ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY ppi_read_write ON public.paddy_production_issues USING ((SELECT public.is_staff((SELECT auth.uid())))) WITH CHECK ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY parties_auth_all ON public.parties USING ((SELECT public.is_staff((SELECT auth.uid())))) WITH CHECK ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY pending_issue_activity_authenticated_access ON public.pending_issue_activity_states USING ((SELECT public.is_staff((SELECT auth.uid())))) WITH CHECK ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY plant_batch_source_allocations_auth_all ON public.plant_batch_source_allocations USING ((SELECT public.is_staff((SELECT auth.uid())))) WITH CHECK ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY plant_batches_delete_auth ON public.plant_batches USING ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY plant_batches_insert_auth ON public.plant_batches WITH CHECK ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY plant_batches_select_auth ON public.plant_batches USING ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY plant_batches_update_auth ON public.plant_batches USING ((SELECT public.is_staff((SELECT auth.uid())))) WITH CHECK ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY polishing_batch_destinations_read_all ON public.polishing_batch_destinations USING ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY polishing_batch_destinations_write_all ON public.polishing_batch_destinations USING ((SELECT public.is_staff((SELECT auth.uid())))) WITH CHECK ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY polishing_batch_polishers_read_all ON public.polishing_batch_polishers USING ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY polishing_batch_polishers_write_all ON public.polishing_batch_polishers USING ((SELECT public.is_staff((SELECT auth.uid())))) WITH CHECK ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY polishing_batches_read_all ON public.polishing_batches USING ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY polishing_batches_write_all ON public.polishing_batches USING ((SELECT public.is_staff((SELECT auth.uid())))) WITH CHECK ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY polishing_runs_read_all ON public.polishing_runs USING ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY polishing_runs_write_all ON public.polishing_runs USING ((SELECT public.is_staff((SELECT auth.uid())))) WITH CHECK ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY process_cycle_history_auth_read ON public.process_cycle_history USING ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY procurements_read_all ON public.procurements USING ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY procurements_write_all ON public.procurements USING ((SELECT public.is_staff((SELECT auth.uid())))) WITH CHECK ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY production_runs_read_all ON public.production_runs USING ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY production_runs_write_all ON public.production_runs USING ((SELECT public.is_staff((SELECT auth.uid())))) WITH CHECK ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY p_sel ON public.profiles USING ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY "Allow authenticated delete on rice_batches" ON public.rice_batches USING ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY "Allow authenticated insert on rice_batches" ON public.rice_batches WITH CHECK ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY "Allow authenticated select on rice_batches" ON public.rice_batches USING ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY "Allow authenticated update on rice_batches" ON public.rice_batches USING ((SELECT public.is_staff((SELECT auth.uid())))) WITH CHECK ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY rice_sales_read_all ON public.rice_sales USING ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY rice_sales_write_all ON public.rice_sales USING ((SELECT public.is_staff((SELECT auth.uid())))) WITH CHECK ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY sales_read_all ON public.sales USING ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY sales_write_all ON public.sales USING ((SELECT public.is_staff((SELECT auth.uid())))) WITH CHECK ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY storage_activity_events_auth_read ON public.storage_activity_events USING ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY storage_location_locks_auth_read ON public.storage_location_locks USING ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY storage_places_read_all ON public.storage_places USING ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY storage_places_write_all ON public.storage_places USING ((SELECT public.is_staff((SELECT auth.uid())))) WITH CHECK ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY supplier_payments_read_all ON public.supplier_payments USING ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY supplier_payments_write_all ON public.supplier_payments USING ((SELECT public.is_staff((SELECT auth.uid())))) WITH CHECK ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY suppliers_read_all ON public.suppliers USING ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY suppliers_write_all ON public.suppliers USING ((SELECT public.is_staff((SELECT auth.uid())))) WITH CHECK ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY audit_log_select_policy ON public.transaction_audit_log USING ((SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY ur_sel ON public.user_roles USING ((SELECT public.is_staff((SELECT auth.uid()))));

-- The server role is not subject to these rules, so its always-true rules did nothing.
DROP POLICY IF EXISTS p_ins_service ON public.profiles;
DROP POLICY IF EXISTS ur_ins_service ON public.user_roles;

-- Analysis can be deleted only by the staff member who recorded it.
ALTER POLICY analysis_records_delete_auth ON public.analysis_records
  USING (created_by = (SELECT auth.uid()) AND (SELECT public.is_staff((SELECT auth.uid()))));

-- Godown photos and payment proofs: staff only.
ALTER POLICY godown_photos_auth_read ON storage.objects USING (bucket_id = 'godown-photos' AND (SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY godown_photos_auth_insert ON storage.objects WITH CHECK (bucket_id = 'godown-photos' AND (SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY godown_photos_auth_update ON storage.objects USING (bucket_id = 'godown-photos' AND (SELECT public.is_staff((SELECT auth.uid())))) WITH CHECK (bucket_id = 'godown-photos' AND (SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY godown_photos_auth_delete ON storage.objects USING (bucket_id = 'godown-photos' AND (SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY payment_proofs_auth_read ON storage.objects USING (bucket_id = 'payment-proofs' AND (SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY payment_proofs_auth_insert ON storage.objects WITH CHECK (bucket_id = 'payment-proofs' AND (SELECT public.is_staff((SELECT auth.uid()))));
ALTER POLICY payment_proofs_auth_update ON storage.objects USING (bucket_id = 'payment-proofs' AND (SELECT public.is_staff((SELECT auth.uid())))) WITH CHECK (bucket_id = 'payment-proofs' AND (SELECT public.is_staff((SELECT auth.uid()))));

-- Erasing all data and exporting the full backup are run by the server only, after it has confirmed the Owner.
REVOKE EXECUTE ON FUNCTION public.master_reset() FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.export_master_reset_backup() FROM PUBLIC, anon, authenticated;


-- ===== 37_issue_to_production_loads_machines.sql =====
CREATE OR REPLACE FUNCTION public.complete_silo_loading(silo_id uuid, expected_issue_id uuid DEFAULT NULL::uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_issue_id uuid;
  v_qty_qtl numeric := 0;
  v_assigned_qtl numeric := 0;
  v_run record;
  v_type text;
  v_process text;
  v_variety text;
  v_lot text;
  v_machine boolean;
  v_batch_id uuid;
  v_plant_batch_id uuid;
  v_loaded numeric;
BEGIN
  SELECT sp.loading_issue_id, sp.loading_qty_qtl, sp.type, sp.loading_process, sp.loading_variety
  INTO v_issue_id, v_qty_qtl, v_type, v_process, v_variety
  FROM public.storage_places sp
  WHERE sp.id = silo_id
    AND sp.activity_status = 'loading'
    AND (expected_issue_id IS NULL OR sp.loading_issue_id = expected_issue_id)
  FOR UPDATE;

  IF NOT FOUND THEN
    RETURN;
  END IF;
  v_machine := v_type IN ('dryer', 'cooker', 'boiler');
  -- What was sent, and what arrives after the deductions and additions entered on the loading card.
  v_loaded := v_qty_qtl;
  IF COALESCE(v_qty_qtl, 0) > 0 AND v_issue_id IS NOT NULL THEN
    v_qty_qtl := public.take_transfer_adjustments('issue_to_production', v_issue_id, silo_id, v_qty_qtl,
      jsonb_build_object('paddy_issued_for_production_id', v_issue_id));
  END IF;

  UPDATE public.storage_places sp
  SET activity_status = 'holding',
      loaded_at = now(),
      loading_completed_by = auth.uid()
  WHERE sp.id = silo_id
    AND sp.activity_status = 'loading'
    AND (expected_issue_id IS NULL OR sp.loading_issue_id = expected_issue_id);

  IF v_qty_qtl IS NOT NULL AND v_qty_qtl > 0 THEN
    UPDATE public.storage_places sp
    SET quantity = COALESCE(sp.quantity, (
          SELECT SUM(lot.quantity_qtl) FROM public.godown_lot_inventory AS lot WHERE lot.godown_id = sp.id
        ), 0) + v_qty_qtl,
        loading_qty_qtl = NULL,
        loading_issue_id = NULL,
        loading_batti_id = NULL,
        -- A machine keeps the name of what it was loaded with until it is started.
        loading_process = CASE WHEN v_machine THEN sp.loading_process ELSE NULL END,
        loading_variety = CASE WHEN v_machine THEN sp.loading_variety ELSE NULL END,
        loading_started_at = NULL,
        loading_started_by = NULL
    WHERE sp.id = silo_id
      AND sp.activity_status = 'holding'
      AND (expected_issue_id IS NULL OR sp.loading_issue_id = expected_issue_id OR sp.loading_issue_id IS NULL);
  ELSE
    UPDATE public.storage_places sp
    SET loading_qty_qtl = NULL,
        loading_issue_id = NULL,
        loading_batti_id = NULL,
        loading_process = NULL,
        loading_variety = NULL,
        loading_started_at = NULL,
        loading_started_by = NULL
    WHERE sp.id = silo_id
      AND sp.activity_status = 'holding';
  END IF;

  -- A paddy silo reads its lots from the issue's production records. Any other kind of
  -- container gets an arrival in the movement record instead, like every other load into it.
  IF v_machine THEN
    -- A dryer, cooker or boiler holds the paddy like any other load into it: the machine
    -- shows it, and it waits there as a load the machine can start in Plant.
    UPDATE public.storage_places AS sp
    SET activity_status = CASE
          WHEN sp.type = 'dryer' AND sp.dryer_operating_status = 'running' THEN 'drying'
          WHEN sp.type <> 'dryer' AND EXISTS (
            SELECT 1 FROM public.cooker_operations AS op
            WHERE op.cooker_id = sp.id AND op.status = 'cooking'
          ) THEN 'cooking'
          ELSE 'holding'
        END,
        drying_status = CASE
          WHEN sp.type = 'dryer' AND sp.dryer_operating_status IS DISTINCT FROM 'running' THEN 'holding'
          ELSE sp.drying_status
        END
    WHERE sp.id = silo_id;
    IF COALESCE(v_qty_qtl, 0) > 0 THEN
      SELECT issue.batch_id INTO v_batch_id
      FROM public.paddy_issued_for_production AS issue WHERE issue.id = v_issue_id;
      v_plant_batch_id := gen_random_uuid();
      INSERT INTO public.plant_batches(
        id, drying_session_id, plant_batch_number, originating_issue_id,
        source_batch_type, source_batch_id, issued_quantity, lifecycle_version
      ) VALUES (
        v_plant_batch_id, 'clean-issue-' || gen_random_uuid()::text, nextval('public.plant_batch_seq'),
        v_issue_id, 'paddy_batch', v_batch_id, v_qty_qtl, 'clean_v1'
      );
      IF v_type = 'dryer' THEN
        INSERT INTO public.dryer_holding_entries(dryer_id, plant_batch_id, quantity, status, entered_at, transferred_at)
        VALUES (silo_id, v_plant_batch_id, v_qty_qtl, 'open', now(), now());
      ELSE
        INSERT INTO public.cooker_holding_entries(cooker_id, plant_batch_id, quantity, status, entered_at, transferred_at)
        VALUES (silo_id, v_plant_batch_id, v_qty_qtl, 'open', now(), now());
      END IF;
      INSERT INTO public.plant_batch_source_allocations(
        plant_batch_id, source_silo_id, source_batch_type, source_batch_id, source_issue_id, quantity
      ) VALUES (
        v_plant_batch_id, NULL, 'paddy_batch', v_batch_id, v_issue_id, v_qty_qtl
      );
      -- The arrival in the movement record, so every screen can name what the machine holds.
      INSERT INTO public.drying_events(
        unload_silo_id, qty, status, created_at, unloaded_at, process, variety,
        paddy_issued_for_production_id, plant_batch_id
      ) VALUES (
        silo_id, v_qty_qtl, 'unloaded', now(), now(),
        NULLIF(trim(COALESCE(v_process, '')), ''), NULLIF(trim(COALESCE(v_variety, '')), ''),
        v_issue_id, v_plant_batch_id
      );
    END IF;
  ELSIF v_type IS DISTINCT FROM 'paddy_silo' AND COALESCE(v_qty_qtl, 0) > 0 THEN
    INSERT INTO public.drying_events(
      unload_silo_id, qty, status, created_at, unloaded_at, process, variety,
      paddy_issued_for_production_id
    ) VALUES (
      silo_id, v_qty_qtl, 'unloaded', now(), now(),
      NULLIF(trim(COALESCE(v_process, '')), ''), NULLIF(trim(COALESCE(v_variety, '')), ''),
      v_issue_id
    );
    IF v_type IN ('godown', 'godown_silos') THEN
      SELECT NULLIF(trim(intake.lot_number), '') INTO v_lot
      FROM public.paddy_issued_for_production AS issue
      JOIN public.paddy_intakes AS intake ON intake.batch_id = issue.batch_id
      WHERE issue.id = v_issue_id AND NULLIF(trim(intake.lot_number), '') IS NOT NULL
      LIMIT 1;
      INSERT INTO public.godown_lot_inventory (godown_id, lot_number, quantity_qtl)
      VALUES (silo_id, COALESCE(v_lot, '—'), v_qty_qtl)
      ON CONFLICT (godown_id, lot_number) DO UPDATE
      SET quantity_qtl = godown_lot_inventory.quantity_qtl + EXCLUDED.quantity_qtl,
          updated_at = now();
    END IF;
  END IF;

  IF v_issue_id IS NOT NULL AND v_type = 'paddy_silo' THEN
    -- What this issue already has on this silo counts first, so records meant for another
    -- container are not pulled in.
    SELECT COALESCE(SUM(pr.paddy_used_qtl), 0) INTO v_assigned_qtl
    FROM public.production_runs pr
    WHERE pr.paddy_issued_for_production_id = v_issue_id AND pr.paddy_silo_id = silo_id;
    FOR v_run IN
      SELECT pr.id, pr.paddy_used_qtl
      FROM public.production_runs pr
      WHERE pr.paddy_issued_for_production_id = v_issue_id
        AND pr.paddy_silo_id IS NULL
      ORDER BY pr.created_at
    LOOP
      EXIT WHEN v_assigned_qtl >= COALESCE(v_loaded, 0);
      UPDATE public.production_runs pr
      SET paddy_silo_id = silo_id
      WHERE pr.id = v_run.id;
      v_assigned_qtl := v_assigned_qtl + COALESCE(v_run.paddy_used_qtl, 0);
    END LOOP;
    -- A paddy silo counts the issue's production records, so the difference is its own movement.
    IF v_qty_qtl < v_loaded THEN
      INSERT INTO public.drying_events(paddy_silo_id, qty, status, created_at, unloaded_at, process, variety, paddy_issued_for_production_id)
      VALUES (silo_id, v_loaded - v_qty_qtl, 'unloaded', now(), now(),
        NULLIF(trim(COALESCE(v_process, '')), ''), NULLIF(trim(COALESCE(v_variety, '')), ''), v_issue_id);
    ELSIF v_qty_qtl > v_loaded THEN
      INSERT INTO public.drying_events(unload_silo_id, qty, status, created_at, unloaded_at, process, variety, paddy_issued_for_production_id)
      VALUES (silo_id, v_qty_qtl - v_loaded, 'unloaded', now(), now(),
        NULLIF(trim(COALESCE(v_process, '')), ''), NULLIF(trim(COALESCE(v_variety, '')), ''), v_issue_id);
    END IF;
  END IF;
END;
$function$;


-- ===== 38_direct_to_plant_follows_issue_to_production.sql =====
-- Direct to Plant unloading follows Issue to Production: any allowed place, several places
-- in fill order, deductions and additions per place, and a dryer, cooker or boiler receives
-- the paddy as a load it can start.

ALTER TABLE public.paddy_intakes ADD COLUMN IF NOT EXISTS unload_destinations jsonb;
COMMENT ON COLUMN public.paddy_intakes.unload_destinations IS
  'Direct to Plant: the places chosen at Start Unloading, in fill order, as [{place_id, quantity}] with the quantity reserved in each.';

ALTER TABLE public.transfer_adjustments DROP CONSTRAINT IF EXISTS transfer_adjustments_workflow_type_check;
ALTER TABLE public.transfer_adjustments ADD CONSTRAINT transfer_adjustments_workflow_type_check
  CHECK (workflow_type = ANY (ARRAY['issue_to_production', 'issue_to_dryer', 'issue_to_cooker', 'dryer_unload',
    'cooker_unload', 'mill', 'storage_transfer', 'direct_to_plant']));

-- Start Unloading for a Direct to Plant truck: the gross weight is reserved across the chosen
-- places in the order they were picked, each filled up to its free capacity.
CREATE OR REPLACE FUNCTION public.start_direct_to_plant_unload(
  p_intake_id uuid, p_place_ids uuid[], p_batti_id uuid DEFAULT NULL, p_process text DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
AS $function$
DECLARE
  v_intake public.paddy_intakes%ROWTYPE;
  v_batch public.paddy_batches%ROWTYPE;
  v_place public.storage_places%ROWTYPE;
  v_process text := NULLIF(lower(trim(COALESCE(p_process, ''))), '');
  v_left numeric;
  v_free numeric;
  v_take numeric;
  v_dests jsonb := '[]'::jsonb;
  v_names text[] := ARRAY[]::text[];
  v_first uuid;
  v_id uuid;
BEGIN
  IF NOT public.is_staff(auth.uid()) THEN
    RAISE EXCEPTION 'Only mill staff can start an unload';
  END IF;
  SELECT * INTO v_intake FROM public.paddy_intakes WHERE id = p_intake_id FOR UPDATE;
  IF v_intake.id IS NULL THEN RAISE EXCEPTION 'Paddy intake not found'; END IF;
  IF v_intake.unload_completed_at IS NOT NULL THEN RAISE EXCEPTION 'This unload is already completed'; END IF;
  IF v_intake.unload_started_at IS NOT NULL THEN RAISE EXCEPTION 'Unloading has already started for this truck'; END IF;
  SELECT * INTO v_batch FROM public.paddy_batches WHERE id = v_intake.batch_id FOR UPDATE;
  IF v_batch.id IS NULL THEN RAISE EXCEPTION 'Paddy batch not found'; END IF;
  IF v_batch.storage_choice = 'stored' THEN RAISE EXCEPTION 'This truck is stored directly, not sent to the plant'; END IF;
  IF v_process IS NULL THEN RAISE EXCEPTION 'Select the actual process before starting unload'; END IF;
  IF COALESCE(array_length(p_place_ids, 1), 0) = 0 THEN RAISE EXCEPTION 'Select where to unload'; END IF;

  v_left := COALESCE(v_intake.gross_weight_qtl, 0);
  FOREACH v_id IN ARRAY p_place_ids LOOP
    EXIT WHEN v_left <= 0.0001;
    CONTINUE WHEN v_dests @> jsonb_build_array(jsonb_build_object('place_id', v_id));
    SELECT * INTO v_place FROM public.storage_places WHERE id = v_id FOR UPDATE;
    IF v_place.id IS NULL THEN RAISE EXCEPTION 'Selected storage location was not found'; END IF;
    IF lower(COALESCE(v_place.activity_status, '')) IN ('loading', 'unloading') THEN
      RAISE EXCEPTION '% is being loaded or unloaded right now', v_place.name;
    END IF;
    v_free := CASE WHEN v_place.capacity IS NULL THEN v_left
      ELSE GREATEST(0, v_place.capacity - COALESCE(v_place.quantity, 0)) END;
    v_take := round(LEAST(v_left, v_free), 3);
    CONTINUE WHEN v_take <= 0;
    UPDATE public.storage_places
    SET activity_status = 'loading', loading_started_at = now(), loading_started_by = auth.uid(),
        loading_issue_id = NULL, loading_qty_qtl = v_take, loading_batti_id = p_batti_id,
        loading_process = v_process, loading_variety = NULLIF(trim(COALESCE(v_batch.variety, '')), '')
    WHERE id = v_id;
    v_dests := v_dests || jsonb_build_array(jsonb_build_object('place_id', v_id, 'quantity', v_take));
    v_names := v_names || v_place.name;
    v_first := COALESCE(v_first, v_id);
    v_left := v_left - v_take;
  END LOOP;
  IF v_left > 0.0001 THEN
    RAISE EXCEPTION 'The selected places cannot hold this truck: % ton has nowhere to go. Select more places.', round(v_left, 3);
  END IF;

  UPDATE public.paddy_intakes
  SET unload_started_at = now(), batti_id = p_batti_id, paddy_silo_id = v_first, unload_destinations = v_dests
  WHERE id = p_intake_id;
  UPDATE public.paddy_batches
  SET process = v_process, location = array_to_string(v_names, ', ')
  WHERE id = v_batch.id;
  RETURN v_dests;
END;
$function$;
REVOKE ALL ON FUNCTION public.start_direct_to_plant_unload(uuid, uuid[], uuid, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.start_direct_to_plant_unload(uuid, uuid[], uuid, text) TO authenticated;

-- What arrives in one place when a Direct to Plant unload is completed. A paddy silo keeps
-- its issued-to-production record, a dryer, cooker or boiler gets a load it can start, and any
-- other kind gets an arrival in the movement record, exactly as a load from Issue to Production.
CREATE OR REPLACE FUNCTION public.land_intake_in_place(
  p_place_id uuid, p_issue_id uuid, p_batch_id uuid, p_qty numeric, p_process text, p_variety text, p_lot text
) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
AS $function$
DECLARE
  v_type text;
  v_machine boolean;
  v_qty numeric := GREATEST(0, COALESCE(p_qty, 0));
  v_process text := NULLIF(trim(COALESCE(p_process, '')), '');
  v_variety text := NULLIF(trim(COALESCE(p_variety, '')), '');
  v_plant_batch_id uuid;
BEGIN
  SELECT sp.type INTO v_type FROM public.storage_places sp WHERE sp.id = p_place_id FOR UPDATE;
  IF v_type IS NULL THEN RAISE EXCEPTION 'Selected storage location was not found'; END IF;
  v_machine := v_type IN ('dryer', 'cooker', 'boiler');

  UPDATE public.storage_places sp
  SET quantity = COALESCE(sp.quantity, (
        SELECT SUM(lot.quantity_qtl) FROM public.godown_lot_inventory AS lot WHERE lot.godown_id = sp.id
      ), 0) + v_qty,
      activity_status = 'holding',
      loaded_at = now(),
      loading_completed_by = auth.uid(),
      loading_qty_qtl = NULL, loading_issue_id = NULL, loading_batti_id = NULL,
      -- A machine keeps the name of what it was loaded with until it is started.
      loading_process = CASE WHEN v_machine AND v_qty > 0 THEN v_process ELSE NULL END,
      loading_variety = CASE WHEN v_machine AND v_qty > 0 THEN v_variety ELSE NULL END,
      loading_started_at = NULL, loading_started_by = NULL
  WHERE sp.id = p_place_id;

  IF v_machine THEN
    UPDATE public.storage_places AS sp
    SET activity_status = CASE
          WHEN sp.type = 'dryer' AND sp.dryer_operating_status = 'running' THEN 'drying'
          WHEN sp.type <> 'dryer' AND EXISTS (
            SELECT 1 FROM public.cooker_operations AS op WHERE op.cooker_id = sp.id AND op.status = 'cooking'
          ) THEN 'cooking'
          ELSE 'holding'
        END,
        drying_status = CASE
          WHEN sp.type = 'dryer' AND sp.dryer_operating_status IS DISTINCT FROM 'running' THEN 'holding'
          ELSE sp.drying_status
        END
    WHERE sp.id = p_place_id;
  END IF;
  IF v_qty <= 0 THEN RETURN; END IF;

  IF v_type = 'paddy_silo' THEN
    INSERT INTO public.drying_events(dryer_id, paddy_silo_id, unload_silo_id, qty, status, created_at, paddy_issued_for_production_id)
    VALUES (NULL, NULL, p_place_id, v_qty, 'issued_to_production', now(), p_issue_id);
  ELSIF v_machine THEN
    v_plant_batch_id := gen_random_uuid();
    INSERT INTO public.plant_batches(
      id, drying_session_id, plant_batch_number, originating_issue_id,
      source_batch_type, source_batch_id, issued_quantity, lifecycle_version
    ) VALUES (
      v_plant_batch_id, 'clean-issue-' || gen_random_uuid()::text, nextval('public.plant_batch_seq'),
      p_issue_id, 'paddy_batch', p_batch_id, v_qty, 'clean_v1'
    );
    IF v_type = 'dryer' THEN
      INSERT INTO public.dryer_holding_entries(dryer_id, plant_batch_id, quantity, status, entered_at, transferred_at)
      VALUES (p_place_id, v_plant_batch_id, v_qty, 'open', now(), now());
    ELSE
      INSERT INTO public.cooker_holding_entries(cooker_id, plant_batch_id, quantity, status, entered_at, transferred_at)
      VALUES (p_place_id, v_plant_batch_id, v_qty, 'open', now(), now());
    END IF;
    INSERT INTO public.plant_batch_source_allocations(
      plant_batch_id, source_silo_id, source_batch_type, source_batch_id, source_issue_id, quantity
    ) VALUES (v_plant_batch_id, NULL, 'paddy_batch', p_batch_id, p_issue_id, v_qty);
    INSERT INTO public.drying_events(
      unload_silo_id, qty, status, created_at, unloaded_at, process, variety,
      paddy_issued_for_production_id, plant_batch_id
    ) VALUES (p_place_id, v_qty, 'unloaded', now(), now(), v_process, v_variety, p_issue_id, v_plant_batch_id);
  ELSE
    INSERT INTO public.drying_events(
      unload_silo_id, qty, status, created_at, unloaded_at, process, variety, paddy_issued_for_production_id
    ) VALUES (p_place_id, v_qty, 'unloaded', now(), now(), v_process, v_variety, p_issue_id);
    IF v_type IN ('godown', 'godown_silos') THEN
      INSERT INTO public.godown_lot_inventory (godown_id, lot_number, quantity_qtl)
      VALUES (p_place_id, COALESCE(NULLIF(trim(COALESCE(p_lot, '')), ''), '—'), v_qty)
      ON CONFLICT (godown_id, lot_number) DO UPDATE
      SET quantity_qtl = godown_lot_inventory.quantity_qtl + EXCLUDED.quantity_qtl, updated_at = now();
    END IF;
  END IF;
END;
$function$;
REVOKE ALL ON FUNCTION public.land_intake_in_place(uuid, uuid, uuid, numeric, text, text, text) FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.complete_paddy_intake(p_intake_id uuid, p_tare numeric, p_deduction numeric, p_bag_size text DEFAULT NULL::text, p_number_of_bags integer DEFAULT NULL::integer, p_lot_number text DEFAULT NULL::text, p_remarks text DEFAULT NULL::text, p_process text DEFAULT 'raw rice'::text, p_batti_id uuid DEFAULT NULL::uuid, p_paddy_silo_id uuid DEFAULT NULL::uuid, p_start_location_id uuid DEFAULT NULL::uuid, p_storage_image_url text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_intake public.paddy_intakes%ROWTYPE;
  v_batch public.paddy_batches%ROWTYPE;
  v_is_stored_direct boolean;
  v_selected_silo_id uuid;
  v_physical_qty numeric;
  v_payable_qty numeric;
  v_current_qty numeric;
  v_capacity numeric;
  v_new_issue_id uuid;
  v_batch_issue_name text;
  v_current_email text;
  -- The places chosen at Start Unloading; when present they replace the single silo below.
  v_dests jsonb;
  v_many boolean;
  v_dest record;
  v_count integer;
  v_left numeric;
  v_take numeric;
  v_received numeric;
  v_landed jsonb := '[]'::jsonb;
BEGIN
  SELECT * INTO v_intake
  FROM public.paddy_intakes
  WHERE id = p_intake_id
  FOR UPDATE;

  IF v_intake.id IS NULL THEN
    RAISE EXCEPTION 'Paddy intake not found';
  END IF;

  SELECT * INTO v_batch
  FROM public.paddy_batches
  WHERE id = v_intake.batch_id
  FOR UPDATE;

  IF v_batch.id IS NULL THEN
    RAISE EXCEPTION 'Paddy batch not found';
  END IF;

  v_physical_qty := GREATEST(0, COALESCE(v_intake.gross_weight_qtl, 0) - COALESCE(p_tare, 0));
  v_payable_qty := GREATEST(0, v_physical_qty - COALESCE(p_deduction, 0));
  v_is_stored_direct := v_batch.storage_choice = 'stored';
  v_dests := v_intake.unload_destinations;
  v_many := NOT v_is_stored_direct AND v_dests IS NOT NULL
    AND jsonb_typeof(v_dests) = 'array' AND jsonb_array_length(v_dests) > 0;
  v_selected_silo_id := CASE
    WHEN v_is_stored_direct THEN p_paddy_silo_id
    WHEN v_many THEN v_intake.paddy_silo_id
    ELSE COALESCE(p_paddy_silo_id, p_start_location_id)
  END;

  UPDATE public.paddy_batches
  SET net_quantity_qtl = v_physical_qty,
      remaining_qtl = v_physical_qty,
      status = CASE
        WHEN v_batch.storage_choice IN ('drying', 'direct_production') THEN 'in_production'::batch_status
        ELSE 'available'::batch_status
      END,
      storage_image_url = p_storage_image_url,
      bag_size = p_bag_size
  WHERE id = v_batch.id;

  UPDATE public.paddy_intakes
  SET tare_weight_qtl = COALESCE(p_tare, 0),
      deduction_qtl = COALESCE(p_deduction, 0),
      net_quantity_qtl = v_physical_qty,
      bag_size = p_bag_size,
      number_of_bags = p_number_of_bags,
      lot_number = NULLIF(trim(COALESCE(p_lot_number, '')), ''),
      remarks = p_remarks,
      unload_completed_at = now(),
      batti_id = p_batti_id,
      paddy_silo_id = CASE WHEN v_is_stored_direct THEN p_paddy_silo_id ELSE v_selected_silo_id END
  WHERE id = p_intake_id;

  IF NOT v_is_stored_direct AND NOT v_many AND v_selected_silo_id IS NOT NULL THEN
    SELECT quantity, capacity INTO v_current_qty, v_capacity
    FROM public.storage_places
    WHERE id = v_selected_silo_id
    FOR UPDATE;

    IF v_current_qty IS NULL THEN
      RAISE EXCEPTION 'Selected paddy silo was not found';
    END IF;

    IF v_capacity IS NOT NULL AND v_current_qty + v_physical_qty > v_capacity THEN
      RAISE EXCEPTION 'Selected paddy silo does not have enough remaining capacity to accept this unload';
    END IF;

    UPDATE public.storage_places
    SET quantity = v_current_qty + v_physical_qty,
        activity_status = 'holding',
        loaded_at = now(),
        loading_qty_qtl = NULL,
        loading_started_at = NULL,
        loading_batti_id = NULL
    WHERE id = v_selected_silo_id;
  END IF;

  IF v_batch.storage_choice IN ('drying', 'direct_production') THEN
    SELECT email INTO v_current_email FROM public.profiles WHERE id = auth.uid();

    SELECT public.get_next_input_batch_name() INTO v_batch_issue_name;
    IF v_batch_issue_name IS NULL OR trim(v_batch_issue_name) = '' THEN
      v_batch_issue_name := 'INPUT BATCH 1';
    END IF;

    UPDATE public.paddy_batches
    SET remaining_qtl = GREATEST(0, v_physical_qty - v_physical_qty),
        status = 'in_production'::batch_status
    WHERE id = v_batch.id;

    INSERT INTO public.paddy_issued_for_production (
      batch_id,
      issued_qty,
      issued_date,
      issue_name,
      issued_by_email,
      issued_at,
      process,
      auto_issued
    )
    VALUES (
      v_batch.id,
      v_physical_qty,
      now(),
      v_batch_issue_name,
      v_current_email,
      now(),
      COALESCE(p_process, 'raw rice'),
      true
    )
    RETURNING id INTO v_new_issue_id;

    IF p_paddy_silo_id IS NOT NULL AND NOT v_is_stored_direct AND NOT v_many THEN
      INSERT INTO public.drying_events (
        dryer_id,
        paddy_silo_id,
        unload_silo_id,
        qty,
        status,
        created_at,
        paddy_issued_for_production_id
      )
      VALUES (
        NULL,
        NULL,
        p_paddy_silo_id,
        v_physical_qty,
        'issued_to_production',
        now(),
        v_new_issue_id
      );
    END IF;

    PERFORM public.record_input_batch_event(
      v_new_issue_id,
      'issued_to_production',
      'Issued to production: ' || COALESCE(v_batch.batch_number::text, 'batch') || ' — ' || v_physical_qty,
      jsonb_build_object(
        'issue_name', v_batch_issue_name,
        'issued_qty', v_physical_qty,
        'batch_id', v_batch.id,
        'batch_number', v_batch.batch_number
      )
    );
  END IF;

  -- The weighed quantity fills the chosen places in the order they were picked; the last one
  -- takes whatever is left. Each place then receives it less its deductions, plus its additions.
  IF v_many THEN
    v_left := v_physical_qty;
    v_count := jsonb_array_length(v_dests);
    FOR v_dest IN
      SELECT (item.value->>'place_id')::uuid AS place_id,
             COALESCE((item.value->>'quantity')::numeric, 0) AS reserved,
             item.ordinality AS position
      FROM jsonb_array_elements(v_dests) WITH ORDINALITY AS item(value, ordinality)
      ORDER BY item.ordinality
    LOOP
      v_take := CASE WHEN v_dest.position = v_count THEN v_left ELSE LEAST(v_left, v_dest.reserved) END;
      v_take := GREATEST(0, round(v_take, 3));
      v_left := v_left - v_take;
      v_received := v_take;
      IF v_take > 0 THEN
        v_received := public.take_transfer_adjustments('direct_to_plant', p_intake_id, v_dest.place_id, v_take,
          jsonb_build_object('paddy_issued_for_production_id', v_new_issue_id));
      END IF;
      PERFORM public.land_intake_in_place(
        v_dest.place_id, v_new_issue_id, v_batch.id, v_received,
        COALESCE(p_process, v_batch.process::text, 'raw rice'), v_batch.variety, p_lot_number
      );
      v_landed := v_landed || jsonb_build_array(jsonb_build_object(
        'place_id', v_dest.place_id, 'sent', v_take, 'received', v_received));
    END LOOP;
  END IF;

  RETURN jsonb_build_object(
    'intake_id', v_intake.id,
    'batch_id', v_batch.id,
    'selected_silo_id', v_selected_silo_id,
    'physical_quantity', v_physical_qty,
    'payable_quantity', v_payable_qty,
    'issued_id', v_new_issue_id,
    'destinations', v_landed
  );
END;
$function$;


-- ===== 39_review_fixes.sql =====
-- Fixes from the 23 Dec 2026 review: input-batch accounting, Stored Directly stock,
-- Direct to Plant received quantities, capacity and lock checks, and log wording.

CREATE OR REPLACE FUNCTION public.land_intake_in_place(
  p_place_id uuid, p_issue_id uuid, p_batch_id uuid, p_qty numeric, p_process text, p_variety text, p_lot text
) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
AS $function$
DECLARE
  v_type text;
  v_machine boolean;
  v_qty numeric := GREATEST(0, COALESCE(p_qty, 0));
  v_process text := NULLIF(trim(COALESCE(p_process, '')), '');
  v_variety text := NULLIF(trim(COALESCE(p_variety, '')), '');
  v_plant_batch_id uuid;
BEGIN
  SELECT sp.type INTO v_type FROM public.storage_places sp WHERE sp.id = p_place_id FOR UPDATE;
  IF v_type IS NULL THEN RAISE EXCEPTION 'Selected storage location was not found'; END IF;
  v_machine := v_type IN ('dryer', 'cooker', 'boiler');

  UPDATE public.storage_places sp
  SET quantity = COALESCE(sp.quantity, (
        SELECT SUM(lot.quantity_qtl) FROM public.godown_lot_inventory AS lot WHERE lot.godown_id = sp.id
      ), 0) + v_qty,
      activity_status = 'holding',
      loaded_at = now(),
      loading_completed_by = auth.uid(),
      loading_qty_qtl = NULL, loading_issue_id = NULL, loading_batti_id = NULL,
      -- A machine keeps the name of what it was loaded with until it is started.
      loading_process = CASE WHEN v_machine AND v_qty > 0 THEN v_process ELSE NULL END,
      loading_variety = CASE WHEN v_machine AND v_qty > 0 THEN v_variety ELSE NULL END,
      loading_started_at = NULL, loading_started_by = NULL
  WHERE sp.id = p_place_id;

  IF v_machine THEN
    UPDATE public.storage_places AS sp
    SET activity_status = CASE
          WHEN sp.type = 'dryer' AND sp.dryer_operating_status = 'running' THEN 'drying'
          WHEN sp.type <> 'dryer' AND EXISTS (
            SELECT 1 FROM public.cooker_operations AS op WHERE op.cooker_id = sp.id AND op.status = 'cooking'
          ) THEN 'cooking'
          ELSE 'holding'
        END,
        drying_status = CASE
          WHEN sp.type = 'dryer' AND sp.dryer_operating_status IS DISTINCT FROM 'running' THEN 'holding'
          ELSE sp.drying_status
        END
    WHERE sp.id = p_place_id;
  END IF;
  IF v_qty <= 0 THEN RETURN; END IF;

  IF v_type = 'paddy_silo' THEN
    INSERT INTO public.drying_events(
      dryer_id, paddy_silo_id, unload_silo_id, qty, status, created_at, process, variety, paddy_issued_for_production_id
    ) VALUES (NULL, NULL, p_place_id, v_qty, 'issued_to_production', now(), v_process, v_variety, p_issue_id);
  ELSIF v_machine THEN
    v_plant_batch_id := gen_random_uuid();
    INSERT INTO public.plant_batches(
      id, drying_session_id, plant_batch_number, originating_issue_id,
      source_batch_type, source_batch_id, issued_quantity, lifecycle_version
    ) VALUES (
      v_plant_batch_id, 'clean-issue-' || gen_random_uuid()::text, nextval('public.plant_batch_seq'),
      p_issue_id, 'paddy_batch', p_batch_id, v_qty, 'clean_v1'
    );
    IF v_type = 'dryer' THEN
      INSERT INTO public.dryer_holding_entries(dryer_id, plant_batch_id, quantity, status, entered_at, transferred_at)
      VALUES (p_place_id, v_plant_batch_id, v_qty, 'open', now(), now());
    ELSE
      INSERT INTO public.cooker_holding_entries(cooker_id, plant_batch_id, quantity, status, entered_at, transferred_at)
      VALUES (p_place_id, v_plant_batch_id, v_qty, 'open', now(), now());
    END IF;
    INSERT INTO public.plant_batch_source_allocations(
      plant_batch_id, source_silo_id, source_batch_type, source_batch_id, source_issue_id, quantity
    ) VALUES (v_plant_batch_id, NULL, 'paddy_batch', p_batch_id, p_issue_id, v_qty);
    INSERT INTO public.drying_events(
      unload_silo_id, qty, status, created_at, unloaded_at, process, variety,
      paddy_issued_for_production_id, plant_batch_id
    ) VALUES (p_place_id, v_qty, 'unloaded', now(), now(), v_process, v_variety, p_issue_id, v_plant_batch_id);
  ELSE
    INSERT INTO public.drying_events(
      unload_silo_id, qty, status, created_at, unloaded_at, process, variety, paddy_issued_for_production_id
    ) VALUES (p_place_id, v_qty, 'unloaded', now(), now(), v_process, v_variety, p_issue_id);
    IF v_type IN ('godown', 'godown_silos') THEN
      INSERT INTO public.godown_lot_inventory (godown_id, lot_number, quantity_qtl)
      VALUES (p_place_id, COALESCE(NULLIF(trim(COALESCE(p_lot, '')), ''), '—'), v_qty)
      ON CONFLICT (godown_id, lot_number) DO UPDATE
      SET quantity_qtl = godown_lot_inventory.quantity_qtl + EXCLUDED.quantity_qtl, updated_at = now();
    END IF;
  END IF;
END;
$function$;

CREATE OR REPLACE FUNCTION public.complete_paddy_intake(p_intake_id uuid, p_tare numeric, p_deduction numeric, p_bag_size text DEFAULT NULL::text, p_number_of_bags integer DEFAULT NULL::integer, p_lot_number text DEFAULT NULL::text, p_remarks text DEFAULT NULL::text, p_process text DEFAULT 'raw rice'::text, p_batti_id uuid DEFAULT NULL::uuid, p_paddy_silo_id uuid DEFAULT NULL::uuid, p_start_location_id uuid DEFAULT NULL::uuid, p_storage_image_url text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_intake public.paddy_intakes%ROWTYPE;
  v_batch public.paddy_batches%ROWTYPE;
  v_is_stored_direct boolean;
  v_selected_silo_id uuid;
  v_physical_qty numeric;
  v_payable_qty numeric;
  v_current_qty numeric;
  v_capacity numeric;
  v_new_issue_id uuid;
  v_batch_issue_name text;
  v_current_email text;
  -- The places chosen at Start Unloading; when present they replace the single silo below.
  v_dests jsonb;
  v_many boolean;
  v_dest record;
  v_count integer;
  v_left numeric;
  v_take numeric;
  v_received numeric;
  v_landed jsonb := '[]'::jsonb;
  v_extra numeric := 0;
  v_place_name text;
  v_store_id uuid;
  v_store_type text;
  v_lot text;
BEGIN
  SELECT * INTO v_intake
  FROM public.paddy_intakes
  WHERE id = p_intake_id
  FOR UPDATE;

  IF v_intake.id IS NULL THEN
    RAISE EXCEPTION 'Paddy intake not found';
  END IF;

  SELECT * INTO v_batch
  FROM public.paddy_batches
  WHERE id = v_intake.batch_id
  FOR UPDATE;

  IF v_batch.id IS NULL THEN
    RAISE EXCEPTION 'Paddy batch not found';
  END IF;

  v_physical_qty := GREATEST(0, COALESCE(v_intake.gross_weight_qtl, 0) - COALESCE(p_tare, 0));
  v_payable_qty := GREATEST(0, v_physical_qty - COALESCE(p_deduction, 0));
  v_is_stored_direct := v_batch.storage_choice = 'stored';
  v_dests := v_intake.unload_destinations;
  v_many := NOT v_is_stored_direct AND v_dests IS NOT NULL
    AND jsonb_typeof(v_dests) = 'array' AND jsonb_array_length(v_dests) > 0;
  v_selected_silo_id := CASE
    WHEN v_is_stored_direct THEN p_paddy_silo_id
    WHEN v_many THEN v_intake.paddy_silo_id
    ELSE COALESCE(p_paddy_silo_id, p_start_location_id)
  END;

  UPDATE public.paddy_batches
  SET net_quantity_qtl = v_physical_qty,
      remaining_qtl = v_physical_qty,
      status = CASE
        WHEN v_batch.storage_choice IN ('drying', 'direct_production') THEN 'in_production'::batch_status
        ELSE 'available'::batch_status
      END,
      storage_image_url = p_storage_image_url,
      bag_size = p_bag_size
  WHERE id = v_batch.id;

  UPDATE public.paddy_intakes
  SET tare_weight_qtl = COALESCE(p_tare, 0),
      deduction_qtl = COALESCE(p_deduction, 0),
      net_quantity_qtl = v_physical_qty,
      bag_size = p_bag_size,
      number_of_bags = p_number_of_bags,
      lot_number = NULLIF(trim(COALESCE(p_lot_number, '')), ''),
      remarks = p_remarks,
      unload_completed_at = now(),
      batti_id = p_batti_id,
      paddy_silo_id = CASE WHEN v_is_stored_direct THEN p_paddy_silo_id ELSE v_selected_silo_id END
  WHERE id = p_intake_id;

  IF NOT v_is_stored_direct AND NOT v_many AND v_selected_silo_id IS NOT NULL THEN
    SELECT quantity, capacity INTO v_current_qty, v_capacity
    FROM public.storage_places
    WHERE id = v_selected_silo_id
    FOR UPDATE;

    IF v_current_qty IS NULL THEN
      RAISE EXCEPTION 'Selected paddy silo was not found';
    END IF;

    IF v_capacity IS NOT NULL AND v_current_qty + v_physical_qty > v_capacity THEN
      RAISE EXCEPTION 'Selected paddy silo does not have enough remaining capacity to accept this unload';
    END IF;

    UPDATE public.storage_places
    SET quantity = v_current_qty + v_physical_qty,
        activity_status = 'holding',
        loaded_at = now(),
        loading_qty_qtl = NULL,
        loading_started_at = NULL,
        loading_batti_id = NULL
    WHERE id = v_selected_silo_id;
  END IF;

  -- A Stored Directly truck: the place it was unloaded into stops loading and now holds the
  -- weighed quantity, kept by lot. Issuing the batch from Batches takes it out again
  -- (sync_stored_stock_on_issue).
  IF v_is_stored_direct THEN
    v_store_id := COALESCE(p_paddy_silo_id, p_start_location_id, v_intake.paddy_silo_id);
    IF v_store_id IS NOT NULL THEN
      SELECT sp.type INTO v_store_type FROM public.storage_places sp WHERE sp.id = v_store_id FOR UPDATE;
    END IF;
    IF v_store_type IS NOT NULL THEN
      UPDATE public.storage_places sp
      SET quantity = COALESCE(sp.quantity, (
            SELECT SUM(lot.quantity_qtl) FROM public.godown_lot_inventory AS lot WHERE lot.godown_id = sp.id
          ), 0) + v_physical_qty,
          activity_status = 'holding',
          loaded_at = now(),
          loading_completed_by = auth.uid(),
          loading_qty_qtl = NULL, loading_issue_id = NULL, loading_batti_id = NULL,
          loading_started_at = NULL, loading_started_by = NULL
      WHERE sp.id = v_store_id;
      UPDATE public.storage_places sp SET activity_status = NULL
      WHERE sp.id = v_store_id AND COALESCE(sp.quantity, 0) <= 0;
      IF v_physical_qty > 0 THEN
        v_lot := COALESCE(NULLIF(trim(COALESCE(p_lot_number, '')), ''), '—');
        INSERT INTO public.godown_lots (lot_number, storage_place_id, batch_id, quantity)
        VALUES (v_lot, v_store_id, v_batch.id, v_physical_qty);
        IF v_store_type IN ('godown', 'godown_silos') THEN
          INSERT INTO public.godown_lot_inventory (godown_id, lot_number, quantity_qtl)
          VALUES (v_store_id, v_lot, v_physical_qty)
          ON CONFLICT (godown_id, lot_number) DO UPDATE
          SET quantity_qtl = godown_lot_inventory.quantity_qtl + EXCLUDED.quantity_qtl, updated_at = now();
        END IF;
      END IF;
    END IF;
  END IF;

  IF v_batch.storage_choice IN ('drying', 'direct_production') THEN
    SELECT email INTO v_current_email FROM public.profiles WHERE id = auth.uid();

    SELECT public.get_next_input_batch_name() INTO v_batch_issue_name;
    IF v_batch_issue_name IS NULL OR trim(v_batch_issue_name) = '' THEN
      v_batch_issue_name := 'INPUT BATCH 1';
    END IF;

    UPDATE public.paddy_batches
    SET remaining_qtl = GREATEST(0, v_physical_qty - v_physical_qty),
        status = 'in_production'::batch_status
    WHERE id = v_batch.id;

    INSERT INTO public.paddy_issued_for_production (
      batch_id,
      issued_qty,
      issued_date,
      issue_name,
      issued_by_email,
      issued_at,
      process,
      auto_issued
    )
    VALUES (
      v_batch.id,
      v_physical_qty,
      now(),
      v_batch_issue_name,
      v_current_email,
      now(),
      COALESCE(p_process, 'raw rice'),
      true
    )
    RETURNING id INTO v_new_issue_id;

    IF p_paddy_silo_id IS NOT NULL AND NOT v_is_stored_direct AND NOT v_many THEN
      INSERT INTO public.drying_events (
        dryer_id,
        paddy_silo_id,
        unload_silo_id,
        qty,
        status,
        created_at,
        paddy_issued_for_production_id
      )
      VALUES (
        NULL,
        NULL,
        p_paddy_silo_id,
        v_physical_qty,
        'issued_to_production',
        now(),
        v_new_issue_id
      );
    END IF;

    PERFORM public.record_input_batch_event(
      v_new_issue_id,
      'issued_to_production',
      'Issued to production: ' || COALESCE(v_batch.batch_number::text, 'batch') || ' — ' || v_physical_qty,
      jsonb_build_object(
        'issue_name', v_batch_issue_name,
        'issued_qty', v_physical_qty,
        'batch_id', v_batch.id,
        'batch_number', v_batch.batch_number
      )
    );
  END IF;

  -- The weighed quantity fills the chosen places in the order they were picked; the last one
  -- takes whatever is left. Each place then receives it less its deductions, plus its additions.
  IF v_many THEN
    v_left := v_physical_qty;
    v_count := jsonb_array_length(v_dests);
    FOR v_dest IN
      SELECT (item.value->>'place_id')::uuid AS place_id,
             COALESCE((item.value->>'quantity')::numeric, 0) AS reserved,
             item.ordinality AS position
      FROM jsonb_array_elements(v_dests) WITH ORDINALITY AS item(value, ordinality)
      ORDER BY item.ordinality
    LOOP
      v_take := CASE WHEN v_dest.position = v_count THEN v_left ELSE LEAST(v_left, v_dest.reserved) END;
      v_take := GREATEST(0, round(v_take, 3));
      v_left := v_left - v_take;
      v_received := v_take;
      IF v_take > 0 THEN
        v_received := public.take_transfer_adjustments('direct_to_plant', p_intake_id, v_dest.place_id, v_take,
          jsonb_build_object('paddy_issued_for_production_id', v_new_issue_id));
      END IF;
      -- An addition must still fit: the place was only reserved for what the truck carried.
      SELECT sp.name, sp.capacity, COALESCE(sp.quantity, 0) INTO v_place_name, v_capacity, v_current_qty
      FROM public.storage_places sp WHERE sp.id = v_dest.place_id FOR UPDATE;
      IF v_capacity IS NOT NULL AND v_current_qty + v_received > v_capacity + 0.0005 THEN
        RAISE EXCEPTION '% cannot take % ton: only % ton of space is left there. Reduce the addition.',
          COALESCE(v_place_name, 'The selected place'), round(v_received, 3),
          round(GREATEST(0, v_capacity - v_current_qty), 3);
      END IF;
      v_extra := v_extra + (v_received - v_take);
      PERFORM public.land_intake_in_place(
        v_dest.place_id, v_new_issue_id, v_batch.id, v_received,
        COALESCE(p_process, v_batch.process::text, 'raw rice'), v_batch.variety, p_lot_number
      );
      v_landed := v_landed || jsonb_build_array(jsonb_build_object(
        'place_id', v_dest.place_id, 'quantity', v_received, 'reserved', v_dest.reserved,
        'sent', v_take, 'received', v_received));
    END LOOP;
    -- From here on the truck's places show what each one really received, not the gross reserved.
    UPDATE public.paddy_intakes SET unload_destinations = v_landed WHERE id = p_intake_id;
    IF v_extra <> 0 AND v_batch.storage_choice <> 'direct_production' THEN
      UPDATE public.inventory SET quantity_qtl = quantity_qtl + v_extra, updated_at = now() WHERE product = 'paddy';
    END IF;
  END IF;

  RETURN jsonb_build_object(
    'intake_id', v_intake.id,
    'batch_id', v_batch.id,
    'selected_silo_id', v_selected_silo_id,
    'physical_quantity', v_physical_qty,
    'payable_quantity', v_payable_qty,
    'issued_id', v_new_issue_id,
    'destinations', v_landed
  );
END;
$function$;

-- Every place a truck is unloaded into must be free of another movement, not only the first.
CREATE OR REPLACE FUNCTION public.guard_intake_storage_locations()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_ids uuid[] := ARRAY_REMOVE(ARRAY[NEW.paddy_silo_id, NEW.batti_id], NULL);
BEGIN
  IF NEW.unload_completed_at IS NOT NULL AND OLD.unload_completed_at IS NULL THEN
    IF NEW.unload_destinations IS NOT NULL AND jsonb_typeof(NEW.unload_destinations) = 'array' THEN
      v_ids := v_ids || ARRAY(
        SELECT (item->>'place_id')::uuid
        FROM jsonb_array_elements(NEW.unload_destinations) AS item
        WHERE NULLIF(item->>'place_id', '') IS NOT NULL
      );
    END IF;
    PERFORM public.assert_storage_locations_available(v_ids);
  END IF;
  RETURN NEW;
END;
$function$;

-- A run made from an input batch is measured against that input batch: the paddy left the
-- batch when it was issued, so it is neither checked against nor taken from the batch again.
CREATE OR REPLACE FUNCTION public.prod_apply()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  b RECORD;
  v_issue RECORD;
  existing_used_qtl NUMERIC(18,3);
  requested_remaining NUMERIC(18,3);
BEGIN
  SELECT * INTO b FROM public.paddy_batches WHERE id = NEW.batch_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Batch not found: %', NEW.batch_id;
  END IF;

  IF NEW.paddy_issued_for_production_id IS NOT NULL THEN
    SELECT * INTO v_issue FROM public.paddy_issued_for_production
    WHERE id = NEW.paddy_issued_for_production_id FOR UPDATE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Input batch not found: %', NEW.paddy_issued_for_production_id;
    END IF;
    SELECT COALESCE(SUM(paddy_used_qtl), 0) INTO existing_used_qtl
    FROM public.production_runs
    WHERE paddy_issued_for_production_id = NEW.paddy_issued_for_production_id AND id <> NEW.id;
    requested_remaining := COALESCE(v_issue.issued_qty, 0) - existing_used_qtl;
    IF NEW.paddy_used_qtl > requested_remaining + 0.0005 THEN
      RAISE EXCEPTION 'Used quantity (%) exceeds what is left on this input batch (%)',
        NEW.paddy_used_qtl, GREATEST(0, requested_remaining);
    END IF;
  ELSIF COALESCE(b.production_request_quantity, 0) > 0 THEN
    SELECT COALESCE(SUM(paddy_used_qtl), 0) INTO existing_used_qtl
    FROM public.production_runs
    WHERE batch_id = NEW.batch_id AND id <> NEW.id;
    requested_remaining := COALESCE(b.production_request_quantity, 0) - existing_used_qtl;
    IF NEW.paddy_used_qtl > requested_remaining THEN
      RAISE EXCEPTION 'Used quantity (%) exceeds issued remaining (%)', NEW.paddy_used_qtl, requested_remaining;
    END IF;

    UPDATE public.paddy_batches
    SET production_request_remaining = requested_remaining - NEW.paddy_used_qtl,
        status = CASE
      WHEN requested_remaining - NEW.paddy_used_qtl > 0 THEN 'in_production'::batch_status
      WHEN COALESCE(remaining_qtl, 0) > 0 THEN 'available'::batch_status
      ELSE 'consumed'::batch_status
    END
    WHERE id = NEW.batch_id;
  ELSE
    IF NEW.paddy_used_qtl > b.remaining_qtl THEN
      RAISE EXCEPTION 'Used quantity (%) exceeds batch remaining (%)', NEW.paddy_used_qtl, b.remaining_qtl;
    END IF;

    UPDATE public.paddy_batches
      SET remaining_qtl = remaining_qtl - NEW.paddy_used_qtl,
          status = CASE WHEN remaining_qtl - NEW.paddy_used_qtl <= 0 THEN 'consumed'::batch_status ELSE 'in_production'::batch_status END
      WHERE id = NEW.batch_id;
  END IF;

  IF b.storage_choice <> 'direct_production' THEN
    UPDATE public.inventory SET quantity_qtl = quantity_qtl - NEW.paddy_used_qtl, updated_at = now() WHERE product = 'paddy';
  END IF;

  UPDATE public.inventory SET quantity_qtl = quantity_qtl + NEW.rice_qtl, updated_at = now() WHERE product = 'rice';
  UPDATE public.inventory SET quantity_qtl = quantity_qtl + NEW.bran_qtl, updated_at = now() WHERE product = 'bran';
  UPDATE public.inventory SET quantity_qtl = quantity_qtl + NEW.broken_rice_qtl, updated_at = now() WHERE product = 'broken_rice';
  UPDATE public.inventory SET quantity_qtl = quantity_qtl + NEW.husk_qtl, updated_at = now() WHERE product = 'husk';

  RETURN NEW;
END;
$function$;

-- Paddy from a Stored Directly truck sits in the place it was unloaded into until the batch
-- is issued from Batches; taking an issue back returns it there.
CREATE OR REPLACE FUNCTION public.sync_stored_stock_on_issue()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_batch_id uuid;
  v_new numeric := 0;
  v_old numeric := 0;
  v_delta numeric;
  v_left numeric;
  v_take numeric;
  v_lot record;
BEGIN
  IF TG_OP <> 'DELETE' THEN
    v_batch_id := NEW.batch_id;
    IF NOT COALESCE(NEW.auto_issued, false) AND NOT COALESCE(NEW.is_deleted, false) THEN
      v_new := COALESCE(NEW.issued_qty, 0);
    END IF;
  END IF;
  IF TG_OP <> 'INSERT' THEN
    v_batch_id := COALESCE(v_batch_id, OLD.batch_id);
    IF NOT COALESCE(OLD.auto_issued, false) AND NOT COALESCE(OLD.is_deleted, false) THEN
      v_old := COALESCE(OLD.issued_qty, 0);
    END IF;
  END IF;
  v_delta := v_new - v_old;
  IF v_delta = 0 OR v_batch_id IS NULL THEN RETURN NULL; END IF;

  IF v_delta > 0 THEN
    v_left := v_delta;
    FOR v_lot IN
      SELECT * FROM public.godown_lots
      WHERE batch_id = v_batch_id AND source_event_id IS NULL AND quantity > 0
      ORDER BY created_at, id FOR UPDATE
    LOOP
      EXIT WHEN v_left <= 0;
      v_take := LEAST(v_left, v_lot.quantity);
      v_left := v_left - v_take;
      UPDATE public.godown_lots SET quantity = quantity - v_take WHERE id = v_lot.id;
      UPDATE public.godown_lot_inventory
      SET quantity_qtl = GREATEST(0, quantity_qtl - v_take), updated_at = now()
      WHERE godown_id = v_lot.storage_place_id AND lot_number = v_lot.lot_number;
      UPDATE public.storage_places
      SET quantity = GREATEST(0, COALESCE(quantity, 0) - v_take),
          activity_status = CASE
            WHEN COALESCE(quantity, 0) - v_take <= 0 AND activity_status = 'holding' THEN NULL
            ELSE activity_status
          END
      WHERE id = v_lot.storage_place_id;
    END LOOP;
  ELSE
    SELECT * INTO v_lot FROM public.godown_lots
    WHERE batch_id = v_batch_id AND source_event_id IS NULL
    ORDER BY created_at DESC, id DESC LIMIT 1 FOR UPDATE;
    IF FOUND THEN
      v_take := -v_delta;
      UPDATE public.godown_lots SET quantity = quantity + v_take WHERE id = v_lot.id;
      UPDATE public.godown_lot_inventory
      SET quantity_qtl = quantity_qtl + v_take, updated_at = now()
      WHERE godown_id = v_lot.storage_place_id AND lot_number = v_lot.lot_number;
      UPDATE public.storage_places
      SET quantity = COALESCE(quantity, 0) + v_take,
          activity_status = COALESCE(activity_status, 'holding')
      WHERE id = v_lot.storage_place_id;
    END IF;
  END IF;
  RETURN NULL;
END;
$function$;
REVOKE ALL ON FUNCTION public.sync_stored_stock_on_issue() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_sync_stored_stock_on_issue ON public.paddy_issued_for_production;
CREATE TRIGGER trg_sync_stored_stock_on_issue
AFTER INSERT OR DELETE OR UPDATE OF issued_qty, is_deleted ON public.paddy_issued_for_production
FOR EACH ROW EXECUTE FUNCTION public.sync_stored_stock_on_issue();

-- Weights are kept in tons everywhere.
CREATE OR REPLACE FUNCTION public.record_issue_to_production_activity_event()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
BEGIN
  IF NEW.paddy_silo_id IS NULL THEN
    RETURN NEW;
  END IF;

  INSERT INTO public.storage_activity_events (
    physical_place_id, event_type, workflow_type, workflow_id, quantity, unit, event_at, metadata, created_by
  )
  VALUES (
    NEW.paddy_silo_id, 'issued_to_production', 'issue_to_production', NEW.id, NEW.paddy_used_qtl, 'ton',
    NEW.created_at,
    jsonb_build_object(
      'production_run_id', NEW.id,
      'paddy_issued_for_production_id', NEW.paddy_issued_for_production_id
    ),
    auth.uid()
  )
  ON CONFLICT DO NOTHING;

  RETURN NEW;
END;
$function$;
UPDATE public.storage_activity_events SET unit = 'ton'
WHERE unit = 'qtl' AND workflow_type = 'issue_to_production';

-- A run that only loads paddy into a place has milled nothing yet, and says so.
CREATE OR REPLACE FUNCTION public.tr_log_production_run_added()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
DECLARE
  v_place text;
BEGIN
  IF COALESCE(NEW.rice_qtl, 0) + COALESCE(NEW.bran_qtl, 0) + COALESCE(NEW.broken_rice_qtl, 0) + COALESCE(NEW.husk_qtl, 0) > 0 THEN
    PERFORM public.record_input_batch_event(
      NEW.paddy_issued_for_production_id,
      'production_run_added',
      'Production run recorded: ' || NEW.paddy_used_qtl || ' ton paddy milled, ' || COALESCE(NEW.rice_qtl, 0) || ' ton rice produced'
    );
  ELSE
    SELECT name INTO v_place FROM public.storage_places WHERE id = NEW.paddy_silo_id;
    PERFORM public.record_input_batch_event(
      NEW.paddy_issued_for_production_id,
      'production_run_added',
      'Issued to production: ' || NEW.paddy_used_qtl || ' ton paddy'
        || CASE WHEN v_place IS NOT NULL THEN ' into ' || v_place ELSE '' END
    );
  END IF;
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.tr_audit_prod()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
BEGIN
  IF COALESCE(NEW.rice_qtl, 0) + COALESCE(NEW.bran_qtl, 0) + COALESCE(NEW.broken_rice_qtl, 0) + COALESCE(NEW.husk_qtl, 0) > 0 THEN
    PERFORM public.write_batch_audit(NEW.batch_id, 'production_run', 'production_run',
      'Milled '||NEW.paddy_used_qtl||' ton → rice '||NEW.rice_qtl||' ton ('||COALESCE(round(NEW.recovery_pct::numeric,1)::text,'—')||'% recovery)',
      to_jsonb(NEW));
  ELSE
    PERFORM public.write_batch_audit(NEW.batch_id, 'production_run', 'production_run',
      'Issued '||NEW.paddy_used_qtl||' ton paddy to production', to_jsonb(NEW));
  END IF;
  RETURN NEW;
END $function$;


-- ===== 40_cancel_paddy_unload.sql =====
ALTER TABLE public.paddy_intakes
  ADD COLUMN IF NOT EXISTS cancelled_at timestamptz,
  ADD COLUMN IF NOT EXISTS cancelled_by uuid,
  ADD COLUMN IF NOT EXISTS cancel_reason text;

CREATE OR REPLACE FUNCTION public.cancel_paddy_unload(p_intake_id uuid, p_reason text DEFAULT NULL)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_intake public.paddy_intakes%ROWTYPE;
  v_batch public.paddy_batches%ROWTYPE;
  v_reason text := NULLIF(trim(COALESCE(p_reason, '')), '');
  v_ids uuid[] := ARRAY[]::uuid[];
  v_id uuid;
BEGIN
  IF NOT public.is_staff(auth.uid()) THEN
    RAISE EXCEPTION 'Only mill staff can cancel an unload';
  END IF;
  SELECT * INTO v_intake FROM public.paddy_intakes WHERE id = p_intake_id FOR UPDATE;
  IF v_intake.id IS NULL THEN RAISE EXCEPTION 'Paddy intake not found'; END IF;
  IF v_intake.cancelled_at IS NOT NULL THEN RAISE EXCEPTION 'This unload is already cancelled'; END IF;
  IF v_intake.unload_completed_at IS NOT NULL THEN
    RAISE EXCEPTION 'This unload is already completed and cannot be cancelled';
  END IF;
  SELECT * INTO v_batch FROM public.paddy_batches WHERE id = v_intake.batch_id;

  -- Unloading had started: free every place this truck was reserving.
  IF v_intake.unload_started_at IS NOT NULL THEN
    IF v_intake.unload_destinations IS NOT NULL AND jsonb_typeof(v_intake.unload_destinations) = 'array' THEN
      v_ids := ARRAY(
        SELECT (item->>'place_id')::uuid
        FROM jsonb_array_elements(v_intake.unload_destinations) AS item
        WHERE NULLIF(item->>'place_id', '') IS NOT NULL
      );
    END IF;
    IF v_intake.paddy_silo_id IS NOT NULL THEN v_ids := v_ids || v_intake.paddy_silo_id; END IF;
    IF v_batch.storage_choice = 'stored' AND NULLIF(trim(COALESCE(v_batch.location, '')), '') IS NOT NULL THEN
      v_ids := v_ids || ARRAY(SELECT id FROM public.storage_places WHERE name = v_batch.location);
    END IF;

    FOR v_id IN SELECT DISTINCT unnest(v_ids) LOOP
      -- Another truck still unloading into the same place keeps it marked as loading.
      CONTINUE WHEN EXISTS (
        SELECT 1
        FROM public.paddy_intakes o
        JOIN public.paddy_batches ob ON ob.id = o.batch_id
        WHERE o.id <> v_intake.id
          AND o.unload_started_at IS NOT NULL
          AND o.unload_completed_at IS NULL
          AND o.cancelled_at IS NULL
          AND (
            o.paddy_silo_id = v_id
            OR COALESCE(o.unload_destinations, '[]'::jsonb) @> jsonb_build_array(jsonb_build_object('place_id', v_id))
            OR (ob.storage_choice = 'stored' AND ob.location = (SELECT name FROM public.storage_places WHERE id = v_id))
          )
      );
      UPDATE public.storage_places
      SET activity_status = CASE WHEN COALESCE(quantity, 0) > 0 THEN 'holding' ELSE NULL END,
          loading_started_at = NULL,
          loading_started_by = NULL,
          loading_qty_qtl = NULL,
          loading_batti_id = NULL,
          loading_process = CASE WHEN COALESCE(quantity, 0) > 0 THEN loading_process ELSE NULL END,
          loading_variety = CASE WHEN COALESCE(quantity, 0) > 0 THEN loading_variety ELSE NULL END
      WHERE id = v_id
        AND lower(COALESCE(activity_status, '')) = 'loading'
        AND loading_issue_id IS NULL;
    END LOOP;

    DELETE FROM public.transfer_adjustments
    WHERE workflow_type = 'direct_to_plant' AND workflow_id = v_intake.id AND status = 'draft';
  END IF;

  UPDATE public.paddy_intakes
  SET cancelled_at = now(), cancelled_by = auth.uid(), cancel_reason = v_reason
  WHERE id = v_intake.id;

  PERFORM public.write_batch_audit(
    v_intake.batch_id, 'unload_cancelled', 'intake',
    'Issue to Unload ' || v_intake.issue_number || ' cancelled · truck ' || COALESCE(v_intake.truck_number, '—')
      || CASE WHEN v_reason IS NULL THEN '' ELSE ' · reason: ' || v_reason END,
    jsonb_build_object('intake_id', v_intake.id, 'issue_number', v_intake.issue_number,
      'reason', v_reason, 'unload_had_started', v_intake.unload_started_at IS NOT NULL)
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.cancel_paddy_unload(uuid, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.cancel_paddy_unload(uuid, text) TO authenticated, service_role;

-- A cancelled truck can no longer be started or completed, whichever screen or function tries.
CREATE OR REPLACE FUNCTION public.guard_cancelled_intake()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO 'public'
AS $function$
BEGIN
  IF OLD.cancelled_at IS NOT NULL AND (
    NEW.unload_started_at IS DISTINCT FROM OLD.unload_started_at
    OR NEW.unload_completed_at IS DISTINCT FROM OLD.unload_completed_at
    OR NEW.cancelled_at IS DISTINCT FROM OLD.cancelled_at
  ) THEN
    RAISE EXCEPTION 'This unload was cancelled and cannot be started or completed';
  END IF;
  IF NEW.cancelled_at IS NOT NULL AND OLD.cancelled_at IS NULL AND NEW.unload_completed_at IS NOT NULL THEN
    RAISE EXCEPTION 'This unload is already completed and cannot be cancelled';
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS trg_guard_cancelled_intake ON public.paddy_intakes;
CREATE TRIGGER trg_guard_cancelled_intake
BEFORE UPDATE ON public.paddy_intakes
FOR EACH ROW EXECUTE FUNCTION public.guard_cancelled_intake();

-- ===== 41_godown_batches.sql =====
-- Godowns: every arrival names its product, lot and variety, and gets a numbered batch.
-- The screen declares the arrival first (plan_godown_arrival); when the grain lands, the
-- lot record takes the planned lot, product and variety and a godown batch is written.

ALTER TABLE public.godown_lot_inventory
  ADD COLUMN IF NOT EXISTS product public.product_type,
  ADD COLUMN IF NOT EXISTS variety text;

CREATE TABLE public.godown_arrival_plans (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  godown_id uuid NOT NULL REFERENCES public.storage_places(id) ON DELETE CASCADE,
  lot_number text NOT NULL,
  product public.product_type NOT NULL,
  variety text,
  quantity numeric NOT NULL DEFAULT 0,
  paddy_batch_id uuid REFERENCES public.paddy_batches(id) ON DELETE CASCADE,
  source text NOT NULL DEFAULT '',
  created_by uuid DEFAULT auth.uid(),
  created_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
CREATE INDEX godown_arrival_plans_godown_idx ON public.godown_arrival_plans (godown_id, created_at);
CREATE INDEX godown_arrival_plans_paddy_batch_idx ON public.godown_arrival_plans (paddy_batch_id);
GRANT SELECT ON public.godown_arrival_plans TO authenticated;
GRANT ALL ON public.godown_arrival_plans TO service_role;
ALTER TABLE public.godown_arrival_plans ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Staff can view godown arrival plans" ON public.godown_arrival_plans
  FOR SELECT TO authenticated USING ((SELECT public.is_staff((SELECT auth.uid()))));

CREATE TABLE public.godown_batches (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  batch_number text NOT NULL,
  product public.product_type NOT NULL,
  godown_id uuid NOT NULL REFERENCES public.storage_places(id) ON DELETE CASCADE,
  lot_number text NOT NULL,
  variety text,
  quantity numeric NOT NULL DEFAULT 0,
  source text NOT NULL DEFAULT '',
  paddy_batch_id uuid REFERENCES public.paddy_batches(id) ON DELETE CASCADE,
  created_by uuid,
  created_at timestamptz NOT NULL DEFAULT now()
);
-- A number made here is never given twice; a truck's own paddy batch number may repeat per godown.
CREATE UNIQUE INDEX godown_batches_number_key ON public.godown_batches (batch_number) WHERE paddy_batch_id IS NULL;
CREATE INDEX godown_batches_product_idx ON public.godown_batches (product, created_at DESC);
CREATE INDEX godown_batches_godown_idx ON public.godown_batches (godown_id, lot_number);
CREATE INDEX godown_batches_paddy_batch_idx ON public.godown_batches (paddy_batch_id);
GRANT SELECT ON public.godown_batches TO authenticated;
GRANT ALL ON public.godown_batches TO service_role;
ALTER TABLE public.godown_batches ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Staff can view godown batches" ON public.godown_batches
  FOR SELECT TO authenticated USING ((SELECT public.is_staff((SELECT auth.uid()))));

CREATE TABLE public.godown_batch_counters (
  product public.product_type PRIMARY KEY,
  last_number bigint NOT NULL DEFAULT 0
);
GRANT ALL ON public.godown_batch_counters TO service_role;
ALTER TABLE public.godown_batch_counters ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Staff can view godown batch counters" ON public.godown_batch_counters
  FOR SELECT TO authenticated USING ((SELECT public.is_staff((SELECT auth.uid()))));

-- Paddy takes the next paddy batch number (PB-); every other product has its own series.
CREATE OR REPLACE FUNCTION public.next_godown_batch_number(p_product public.product_type)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_number bigint;
  v_prefix text;
BEGIN
  IF p_product = 'paddy' THEN
    RETURN public.next_batch_number();
  END IF;
  v_prefix := CASE p_product
    WHEN 'rice' THEN 'RB' WHEN 'broken_rice' THEN 'BRB' WHEN 'husk' THEN 'HB' WHEN 'bran' THEN 'BB' END;
  INSERT INTO public.godown_batch_counters AS counter (product, last_number) VALUES (p_product, 1)
  ON CONFLICT (product) DO UPDATE SET last_number = counter.last_number + 1
  RETURNING counter.last_number INTO v_number;
  RETURN v_prefix || '-' || to_char(now(), 'YYYY') || '-' || lpad(v_number::text, 4, '0');
END;
$function$;
REVOKE EXECUTE ON FUNCTION public.next_godown_batch_number(public.product_type) FROM PUBLIC, anon, authenticated;

-- Said before the grain moves: what is about to arrive in a godown, and into which lot.
CREATE OR REPLACE FUNCTION public.plan_godown_arrival(
  p_godown_id uuid, p_lot_number text, p_product public.product_type, p_variety text,
  p_quantity numeric DEFAULT 0, p_paddy_batch_id uuid DEFAULT NULL, p_source text DEFAULT ''
)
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
  IF NOT EXISTS (SELECT 1 FROM public.storage_places WHERE id = p_godown_id AND type = 'godown') THEN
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
REVOKE EXECUTE ON FUNCTION public.plan_godown_arrival(uuid, text, public.product_type, text, numeric, uuid, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.plan_godown_arrival(uuid, text, public.product_type, text, numeric, uuid, text) TO authenticated, service_role;

-- Grain landing in a godown: the plan closest in quantity decides the lot, product and
-- variety, and the arrival becomes a numbered batch. Without a plan the row is left alone.
CREATE OR REPLACE FUNCTION public.apply_godown_arrival_plan()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_plan public.godown_arrival_plans%ROWTYPE;
  v_number text;
BEGIN
  IF COALESCE(NEW.quantity_qtl, 0) <= 0.0001 THEN
    RETURN NEW;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.storage_places WHERE id = NEW.godown_id AND type = 'godown') THEN
    RETURN NEW;
  END IF;
  SELECT * INTO v_plan
  FROM public.godown_arrival_plans
  WHERE godown_id = NEW.godown_id
  ORDER BY abs(quantity - NEW.quantity_qtl), created_at
  LIMIT 1
  FOR UPDATE;
  IF NOT FOUND THEN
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
REVOKE EXECUTE ON FUNCTION public.apply_godown_arrival_plan() FROM PUBLIC, anon, authenticated;

-- A lot that was empty or never described takes the product and variety of what just arrived.
CREATE OR REPLACE FUNCTION public.describe_godown_lot()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_batch record;
BEGIN
  IF NOT (NEW.quantity_qtl > OLD.quantity_qtl) THEN
    RETURN NULL;
  END IF;
  SELECT batch.product, batch.variety INTO v_batch
  FROM public.godown_batches AS batch
  WHERE batch.godown_id = NEW.godown_id AND batch.lot_number = NEW.lot_number AND batch.created_at = now()
  ORDER BY batch.id
  LIMIT 1;
  IF NOT FOUND THEN
    RETURN NULL;
  END IF;
  IF NEW.product IS NULL OR OLD.quantity_qtl <= 0.0001 THEN
    UPDATE public.godown_lot_inventory SET product = v_batch.product, variety = v_batch.variety WHERE id = NEW.id;
  ELSIF NEW.variety IS NULL AND v_batch.variety IS NOT NULL THEN
    UPDATE public.godown_lot_inventory SET variety = v_batch.variety WHERE id = NEW.id;
  END IF;
  RETURN NULL;
END;
$function$;
REVOKE EXECUTE ON FUNCTION public.describe_godown_lot() FROM PUBLIC, anon, authenticated;

CREATE TRIGGER trg_apply_godown_arrival_plan
  BEFORE INSERT ON public.godown_lot_inventory
  FOR EACH ROW EXECUTE FUNCTION public.apply_godown_arrival_plan();
CREATE TRIGGER trg_describe_godown_lot
  AFTER UPDATE OF quantity_qtl ON public.godown_lot_inventory
  FOR EACH ROW EXECUTE FUNCTION public.describe_godown_lot();

-- A cooker or boiler unloaded into a godown now lands in a lot like every other arrival.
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
BEGIN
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
    UPDATE public.storage_places
    SET quantity = COALESCE(quantity, 0) + v_net,
        activity_status = 'holding',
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
      v_dest.quantity, 'qtl', v_operation.cooker_id, v_dest.target_silo_id,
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
      activity_status = 'holding',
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
    v_total, 'qtl', v_operation.cooker_id, v_event_at,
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
    process, variety, plant_batch_id, cooked_plant_batch_id
  )
  SELECT destination.target_silo_id, destination.quantity + COALESCE((
      SELECT SUM(CASE WHEN adjustment.direction = 'add' THEN adjustment.quantity ELSE -adjustment.quantity END)
      FROM public.transfer_adjustments AS adjustment
      WHERE adjustment.workflow_type = 'cooker_unload' AND adjustment.workflow_id = v_unload.id
        AND adjustment.destination_place_id = destination.target_silo_id AND adjustment.status = 'applied'), 0),
    'unloaded', v_event_at, v_event_at,
    v_operation.process, v_variety, v_operation.plant_batch_id, v_unload.cooked_plant_batch_id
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

-- A master reset also clears godown lots, godown batches and their numbering.
CREATE OR REPLACE FUNCTION public.master_reset()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_table record;
BEGIN
  IF NOT public.is_owner(auth.uid()) THEN
    RAISE EXCEPTION 'Only the owner can perform a master reset';
  END IF;

  -- Clear transactional data where the table exists. CASCADE handles dependent rows.
  FOR v_table IN
    SELECT table_name
    FROM (VALUES
      ('godown_batches'),
      ('godown_arrival_plans'),
      ('godown_batch_counters'),
      ('godown_lot_inventory'),
      ('godown_lots'),
      ('batch_audit_log'),
      ('collections'),
      ('expenses'),
      ('govt_obligations'),
      ('paddy_intakes'),
      ('procurements'),
      ('production_runs'),
      ('polishing_runs'),
      ('polishing_batches'),
      ('polishing_batch_polishers'),
      ('polishing_batch_destinations'),
      ('sales'),
      ('rice_sales'),
      ('supplier_payments'),
      ('storage_activity_events'),
      ('holding_movements'),
      ('holdings'),
      ('storage_location_locks'),
      ('cooker_analysis_records'),
      ('cooker_unload_destinations'),
      ('cooker_unload_batches'),
      ('cooker_runs'),
      ('cooked_plant_batches'),
      ('cooker_operation_sources'),
      ('cooker_operations'),
      ('dryer_source_allocations'),
      ('dryer_holding_entries'),
      ('cooker_holding_entries'),
      ('plant_batch_source_allocations'),
      ('cooked_plant_batch_sources'),
      ('dried_plant_batch_sources'),
      ('dried_plant_batches'),
      ('dryer_runs'),
      ('drying_events'),
      ('plant_batches')
    ) AS tables(table_name)
    WHERE to_regclass(format('public.%I', table_name)) IS NOT NULL
  LOOP
    EXECUTE format('TRUNCATE TABLE public.%I RESTART IDENTITY CASCADE', v_table.table_name);
  END LOOP;

  IF to_regclass('public.storage_places') IS NOT NULL THEN
    UPDATE public.storage_places
    SET quantity = 0,
        activity_status = 'holding',
        drying_status = 'holding',
        drying_session_id = NULL,
        drying_started_at = NULL,
        drying_completed_at = NULL,
        drying_qty = 0,
        drying_started_by = NULL,
        drying_completed_by = NULL,
        unloading_qty = 0,
        dryer_operating_status = 'off',
        loading_started_at = NULL,
        loaded_at = NULL,
        loading_issue_id = NULL,
        loading_qty_qtl = 0,
        loading_batti_id = NULL,
        loading_process = NULL,
        loading_variety = NULL,
        loading_started_by = NULL,
        loading_completed_by = NULL,
        remarks = NULL
    WHERE TRUE;
  END IF;

  IF to_regclass('public.customers') IS NOT NULL THEN
    UPDATE public.customers
    SET outstanding = 0,
        updated_at = now()
    WHERE TRUE;
  END IF;

  IF to_regclass('public.suppliers') IS NOT NULL THEN
    UPDATE public.suppliers
    SET outstanding = 0,
        updated_at = now()
    WHERE TRUE;
  END IF;

  ALTER SEQUENCE IF EXISTS paddy_intakes_id_seq RESTART WITH 1;
  ALTER SEQUENCE IF EXISTS production_runs_id_seq RESTART WITH 1;
  ALTER SEQUENCE IF EXISTS dried_plant_batch_seq RESTART WITH 1;
  ALTER SEQUENCE IF EXISTS cooked_plant_batch_seq RESTART WITH 1;
  ALTER SEQUENCE IF EXISTS cooker_plant_batch_seq RESTART WITH 1;
  ALTER SEQUENCE IF EXISTS plant_batch_seq RESTART WITH 1;
END;
$function$;


-- ===== 42_godown_batch_spans_lots.sql =====
-- One movement can land in a godown as several records (one per source lot). They all
-- belong to the arrival that was planned: the first takes the plan, the rest join its batch.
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
  IF NOT EXISTS (SELECT 1 FROM public.storage_places WHERE id = NEW.godown_id AND type = 'godown') THEN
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


-- ===== 43_issue_and_unload_checks.sql =====
-- Review fixes: issuing into a dryer, cooker or boiler checks the caller, the stock, the room
-- and other movements under way; mill and cooker unloads check room on what arrives; the
-- activity log records tons, the unit every weight is stored in.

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
    SELECT place.name, COALESCE(place.quantity, 0) AS quantity, asked.quantity AS asked,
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
    v_room := v_machine.capacity - COALESCE(v_machine.quantity, 0)
      - CASE WHEN lower(trim(COALESCE(v_machine.activity_status, ''))) = 'loading'
             THEN COALESCE(v_machine.loading_qty_qtl, 0) ELSE 0 END;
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
  UPDATE public.storage_places SET activity_status = 'holding', unloading_qty = 0 WHERE id = v_transfer.source_silo_id;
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
      activity_status = 'holding',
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

-- Every other function that still logged 'qtl' as the unit of a weight stored in tons.
DO $do$
DECLARE
  v_function record;
BEGIN
  FOR v_function IN
    SELECT p.oid
    FROM pg_proc AS p
    JOIN pg_namespace AS n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.prokind = 'f' AND p.prosrc LIKE '%''qtl''%'
  LOOP
    EXECUTE replace(pg_get_functiondef(v_function.oid), '''qtl''', '''ton''');
  END LOOP;
END;
$do$;


-- ===== 44_issue_to_production_checks.sql =====
-- Issue to Production: the load is started in one step that checks everything first, and
-- completing it checks staff, other movements and the room left after additions.

-- May this place take this much more grain right now? Raises with the reason when not.
CREATE OR REPLACE FUNCTION public.assert_place_can_receive_load(p_place_id uuid, p_quantity numeric)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_place public.storage_places;
  v_phase text;
BEGIN
  SELECT * INTO v_place FROM public.storage_places WHERE id = p_place_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'This place does not exist';
  END IF;
  IF COALESCE(p_quantity, 0) <= 0 THEN
    RAISE EXCEPTION 'Enter a quantity for %', v_place.name;
  END IF;
  -- The same reading of "busy" as the cards: the activity, else the drying status.
  v_phase := lower(trim(COALESCE(NULLIF(trim(COALESCE(v_place.activity_status, '')), ''), v_place.drying_status, '')));
  IF v_phase NOT IN ('', 'holding', 'empty', 'available') THEN
    RAISE EXCEPTION '% is busy (%). Wait until it is free.', v_place.name, replace(v_phase, '_', ' ');
  END IF;
  IF v_place.type = 'dryer' AND v_place.dryer_operating_status = 'running' THEN
    RAISE EXCEPTION '% is busy (drying). Wait until it is free.', v_place.name;
  END IF;
  IF v_place.type IN ('cooker', 'boiler') AND EXISTS (
    SELECT 1 FROM public.cooker_operations AS op WHERE op.cooker_id = v_place.id AND op.status = 'cooking'
  ) THEN
    RAISE EXCEPTION '% is busy (running). Wait until it is free.', v_place.name;
  END IF;
  IF EXISTS (SELECT 1 FROM public.storage_location_locks AS held WHERE held.storage_place_id = v_place.id) THEN
    RAISE EXCEPTION '% is part of another movement that is not finished yet', v_place.name;
  END IF;
  IF v_place.capacity IS NOT NULL
     AND COALESCE(v_place.quantity, 0) + COALESCE(p_quantity, 0) > v_place.capacity + 0.0001 THEN
    RAISE EXCEPTION '% has room for only % ton', v_place.name,
      round(GREATEST(v_place.capacity - COALESCE(v_place.quantity, 0), 0), 3);
  END IF;
END;
$function$;
REVOKE EXECUTE ON FUNCTION public.assert_place_can_receive_load(uuid, numeric) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.assert_place_can_receive_load(uuid, numeric) TO service_role;

CREATE OR REPLACE FUNCTION public.record_silo_loading_start(silo_id uuid, issue_id uuid, qty_qtl numeric, batti_id uuid, process_text text, variety_text text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
BEGIN
  IF NOT public.is_staff(auth.uid()) THEN
    RAISE EXCEPTION 'Only mill staff can start a load';
  END IF;
  PERFORM public.assert_place_can_receive_load(silo_id, qty_qtl);
  UPDATE public.storage_places AS sp
  SET activity_status = 'loading',
      loading_started_at = now(),
      loading_issue_id = issue_id,
      loading_qty_qtl = qty_qtl,
      loading_batti_id = batti_id,
      loading_process = process_text,
      loading_variety = variety_text,
      loading_started_by = auth.uid()
  WHERE sp.id = silo_id;
END;
$function$;
REVOKE EXECUTE ON FUNCTION public.record_silo_loading_start(uuid, uuid, numeric, uuid, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.record_silo_loading_start(uuid, uuid, numeric, uuid, text, text) TO authenticated, service_role;

-- Issues paddy into the chosen places in one step: every place and every input batch is
-- checked first, and the usage records and the "loading" marks are saved together or not at all.
-- p_shares: [{ "issue_id": uuid, "place_id": uuid, "quantity": ton }]
CREATE OR REPLACE FUNCTION public.start_issue_to_production(
  p_shares jsonb, p_run_date date, p_batti_id uuid, p_process text, p_variety text
)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_place record;
  v_share record;
  v_issue public.paddy_issued_for_production;
  v_type text;
BEGIN
  IF NOT public.is_staff(auth.uid()) THEN
    RAISE EXCEPTION 'Only mill staff can issue to production';
  END IF;
  IF jsonb_typeof(p_shares) IS DISTINCT FROM 'array' OR jsonb_array_length(p_shares) = 0 THEN
    RAISE EXCEPTION 'Choose where the paddy goes';
  END IF;
  IF EXISTS (
    SELECT 1 FROM jsonb_array_elements(p_shares) AS share
    WHERE COALESCE(NULLIF(share->>'quantity', '')::numeric, 0) <= 0
       OR NULLIF(share->>'place_id', '') IS NULL OR NULLIF(share->>'issue_id', '') IS NULL
  ) THEN
    RAISE EXCEPTION 'Every part of the issue needs a place, an input batch and a quantity';
  END IF;

  -- Every place first, in a fixed order, so nothing is saved when one cannot take its share.
  FOR v_place IN
    SELECT (share->>'place_id')::uuid AS place_id, SUM((share->>'quantity')::numeric) AS quantity
    FROM jsonb_array_elements(p_shares) AS share
    GROUP BY 1 ORDER BY 1
  LOOP
    PERFORM public.assert_place_can_receive_load(v_place.place_id, v_place.quantity);
  END LOOP;

  FOR v_share IN
    SELECT (share->>'issue_id')::uuid AS issue_id, (share->>'place_id')::uuid AS place_id,
           (share->>'quantity')::numeric AS quantity
    FROM jsonb_array_elements(p_shares) WITH ORDINALITY AS item(share, position)
    ORDER BY position
  LOOP
    SELECT * INTO v_issue FROM public.paddy_issued_for_production WHERE id = v_share.issue_id FOR UPDATE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Input batch not found';
    END IF;
    IF v_share.quantity > COALESCE(v_issue.issued_qty, 0) - COALESCE(v_issue.used_qty, 0) + 0.0001 THEN
      RAISE EXCEPTION 'Only % ton is left in %',
        round(GREATEST(COALESCE(v_issue.issued_qty, 0) - COALESCE(v_issue.used_qty, 0), 0), 3),
        COALESCE(v_issue.issue_name, 'this input batch');
    END IF;
    SELECT sp.type INTO v_type FROM public.storage_places AS sp WHERE sp.id = v_share.place_id;
    INSERT INTO public.production_runs(
      run_date, batch_id, paddy_issued_for_production_id, paddy_silo_id, batti_id, process,
      paddy_used_qtl, rice_qtl, bran_qtl, broken_rice_qtl, husk_qtl, notes, created_by
    ) VALUES (
      COALESCE(p_run_date, CURRENT_DATE), v_issue.batch_id, v_issue.id,
      -- Only a paddy silo reads its lots from this record; other kinds get an arrival in the
      -- movement record when the load is completed.
      CASE WHEN v_type = 'paddy_silo' THEN v_share.place_id ELSE NULL END,
      p_batti_id,
      COALESCE(NULLIF(trim(COALESCE(v_issue.process, '')), ''), NULLIF(trim(COALESCE(p_process, '')), ''), 'raw rice'),
      v_share.quantity, 0, 0, 0, 0, NULL, auth.uid()
    );
  END LOOP;

  -- Each place is marked with the input batch that sends it the most.
  FOR v_place IN
    SELECT DISTINCT ON (totals.place_id) totals.place_id, totals.issue_id,
           SUM(totals.quantity) OVER (PARTITION BY totals.place_id) AS quantity
    FROM (
      SELECT (share->>'place_id')::uuid AS place_id, (share->>'issue_id')::uuid AS issue_id,
             SUM((share->>'quantity')::numeric) AS quantity
      FROM jsonb_array_elements(p_shares) AS share
      GROUP BY 1, 2
    ) AS totals
    ORDER BY totals.place_id, totals.quantity DESC, totals.issue_id
  LOOP
    UPDATE public.storage_places AS sp
    SET activity_status = 'loading',
        loading_started_at = now(),
        loading_issue_id = v_place.issue_id,
        loading_qty_qtl = v_place.quantity,
        loading_batti_id = p_batti_id,
        loading_process = NULLIF(trim(COALESCE(p_process, '')), ''),
        loading_variety = NULLIF(trim(COALESCE(p_variety, '')), ''),
        loading_started_by = auth.uid()
    WHERE sp.id = v_place.place_id;
  END LOOP;
END;
$function$;
REVOKE EXECUTE ON FUNCTION public.start_issue_to_production(jsonb, date, uuid, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.start_issue_to_production(jsonb, date, uuid, text, text) TO authenticated, service_role;

CREATE OR REPLACE FUNCTION public.complete_silo_loading(silo_id uuid, expected_issue_id uuid DEFAULT NULL::uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_issue_id uuid;
  v_qty_qtl numeric := 0;
  v_assigned_qtl numeric := 0;
  v_run record;
  v_type text;
  v_process text;
  v_variety text;
  v_lot text;
  v_machine boolean;
  v_batch_id uuid;
  v_plant_batch_id uuid;
  v_loaded numeric;
  v_name text;
  v_capacity numeric;
  v_quantity numeric;
BEGIN
  IF NOT public.is_staff(auth.uid()) THEN
    RAISE EXCEPTION 'Only mill staff can complete a load';
  END IF;
  SELECT sp.loading_issue_id, sp.loading_qty_qtl, sp.type, sp.loading_process, sp.loading_variety, sp.name, sp.capacity, sp.quantity
  INTO v_issue_id, v_qty_qtl, v_type, v_process, v_variety, v_name, v_capacity, v_quantity
  FROM public.storage_places sp
  WHERE sp.id = silo_id
    AND sp.activity_status = 'loading'
    AND (expected_issue_id IS NULL OR sp.loading_issue_id = expected_issue_id)
  FOR UPDATE;

  IF NOT FOUND THEN
    RETURN;
  END IF;
  v_machine := v_type IN ('dryer', 'cooker', 'boiler');
  -- What was sent, and what arrives after the deductions and additions entered on the loading card.
  v_loaded := v_qty_qtl;
  IF COALESCE(v_qty_qtl, 0) > 0 AND v_issue_id IS NOT NULL THEN
    v_qty_qtl := public.take_transfer_adjustments('issue_to_production', v_issue_id, silo_id, v_qty_qtl,
      jsonb_build_object('paddy_issued_for_production_id', v_issue_id));
  END IF;
  -- Nothing lands while the place is part of another unfinished movement.
  IF EXISTS (SELECT 1 FROM public.storage_location_locks AS held WHERE held.storage_place_id = silo_id) THEN
    RAISE EXCEPTION '% is part of another movement that is not finished yet', v_name;
  END IF;
  -- Room is checked on what arrives, so an addition cannot overfill the place.
  IF v_capacity IS NOT NULL AND COALESCE(v_quantity, 0) + COALESCE(v_qty_qtl, 0) > v_capacity + 0.0001 THEN
    RAISE EXCEPTION '% has room for only % ton, but % ton would arrive. Reduce the additions.',
      v_name, round(GREATEST(v_capacity - COALESCE(v_quantity, 0), 0), 3), round(v_qty_qtl, 3);
  END IF;

  UPDATE public.storage_places sp
  SET activity_status = 'holding',
      loaded_at = now(),
      loading_completed_by = auth.uid()
  WHERE sp.id = silo_id
    AND sp.activity_status = 'loading'
    AND (expected_issue_id IS NULL OR sp.loading_issue_id = expected_issue_id);

  IF v_qty_qtl IS NOT NULL AND v_qty_qtl > 0 THEN
    UPDATE public.storage_places sp
    SET quantity = COALESCE(sp.quantity, (
          SELECT SUM(lot.quantity_qtl) FROM public.godown_lot_inventory AS lot WHERE lot.godown_id = sp.id
        ), 0) + v_qty_qtl,
        loading_qty_qtl = NULL,
        loading_issue_id = NULL,
        loading_batti_id = NULL,
        -- A machine keeps the name of what it was loaded with until it is started.
        loading_process = CASE WHEN v_machine THEN sp.loading_process ELSE NULL END,
        loading_variety = CASE WHEN v_machine THEN sp.loading_variety ELSE NULL END,
        loading_started_at = NULL,
        loading_started_by = NULL
    WHERE sp.id = silo_id
      AND sp.activity_status = 'holding'
      AND (expected_issue_id IS NULL OR sp.loading_issue_id = expected_issue_id OR sp.loading_issue_id IS NULL);
  ELSE
    UPDATE public.storage_places sp
    SET loading_qty_qtl = NULL,
        loading_issue_id = NULL,
        loading_batti_id = NULL,
        loading_process = NULL,
        loading_variety = NULL,
        loading_started_at = NULL,
        loading_started_by = NULL
    WHERE sp.id = silo_id
      AND sp.activity_status = 'holding';
  END IF;

  -- A paddy silo reads its lots from the issue's production records. Any other kind of
  -- container gets an arrival in the movement record instead, like every other load into it.
  IF v_machine THEN
    -- A dryer, cooker or boiler holds the paddy like any other load into it: the machine
    -- shows it, and it waits there as a load the machine can start in Plant.
    UPDATE public.storage_places AS sp
    SET activity_status = CASE
          WHEN sp.type = 'dryer' AND sp.dryer_operating_status = 'running' THEN 'drying'
          WHEN sp.type <> 'dryer' AND EXISTS (
            SELECT 1 FROM public.cooker_operations AS op
            WHERE op.cooker_id = sp.id AND op.status = 'cooking'
          ) THEN 'cooking'
          ELSE 'holding'
        END,
        drying_status = CASE
          WHEN sp.type = 'dryer' AND sp.dryer_operating_status IS DISTINCT FROM 'running' THEN 'holding'
          ELSE sp.drying_status
        END
    WHERE sp.id = silo_id;
    IF COALESCE(v_qty_qtl, 0) > 0 THEN
      SELECT issue.batch_id INTO v_batch_id
      FROM public.paddy_issued_for_production AS issue WHERE issue.id = v_issue_id;
      v_plant_batch_id := gen_random_uuid();
      INSERT INTO public.plant_batches(
        id, drying_session_id, plant_batch_number, originating_issue_id,
        source_batch_type, source_batch_id, issued_quantity, lifecycle_version
      ) VALUES (
        v_plant_batch_id, 'clean-issue-' || gen_random_uuid()::text, nextval('public.plant_batch_seq'),
        v_issue_id, 'paddy_batch', v_batch_id, v_qty_qtl, 'clean_v1'
      );
      IF v_type = 'dryer' THEN
        INSERT INTO public.dryer_holding_entries(dryer_id, plant_batch_id, quantity, status, entered_at, transferred_at)
        VALUES (silo_id, v_plant_batch_id, v_qty_qtl, 'open', now(), now());
      ELSE
        INSERT INTO public.cooker_holding_entries(cooker_id, plant_batch_id, quantity, status, entered_at, transferred_at)
        VALUES (silo_id, v_plant_batch_id, v_qty_qtl, 'open', now(), now());
      END IF;
      INSERT INTO public.plant_batch_source_allocations(
        plant_batch_id, source_silo_id, source_batch_type, source_batch_id, source_issue_id, quantity
      ) VALUES (
        v_plant_batch_id, NULL, 'paddy_batch', v_batch_id, v_issue_id, v_qty_qtl
      );
      -- The arrival in the movement record, so every screen can name what the machine holds.
      INSERT INTO public.drying_events(
        unload_silo_id, qty, status, created_at, unloaded_at, process, variety,
        paddy_issued_for_production_id, plant_batch_id
      ) VALUES (
        silo_id, v_qty_qtl, 'unloaded', now(), now(),
        NULLIF(trim(COALESCE(v_process, '')), ''), NULLIF(trim(COALESCE(v_variety, '')), ''),
        v_issue_id, v_plant_batch_id
      );
    END IF;
  ELSIF v_type IS DISTINCT FROM 'paddy_silo' AND COALESCE(v_qty_qtl, 0) > 0 THEN
    INSERT INTO public.drying_events(
      unload_silo_id, qty, status, created_at, unloaded_at, process, variety,
      paddy_issued_for_production_id
    ) VALUES (
      silo_id, v_qty_qtl, 'unloaded', now(), now(),
      NULLIF(trim(COALESCE(v_process, '')), ''), NULLIF(trim(COALESCE(v_variety, '')), ''),
      v_issue_id
    );
    IF v_type IN ('godown', 'godown_silos') THEN
      SELECT NULLIF(trim(intake.lot_number), '') INTO v_lot
      FROM public.paddy_issued_for_production AS issue
      JOIN public.paddy_intakes AS intake ON intake.batch_id = issue.batch_id
      WHERE issue.id = v_issue_id AND NULLIF(trim(intake.lot_number), '') IS NOT NULL
      LIMIT 1;
      INSERT INTO public.godown_lot_inventory (godown_id, lot_number, quantity_qtl)
      VALUES (silo_id, COALESCE(v_lot, '—'), v_qty_qtl)
      ON CONFLICT (godown_id, lot_number) DO UPDATE
      SET quantity_qtl = godown_lot_inventory.quantity_qtl + EXCLUDED.quantity_qtl,
          updated_at = now();
    END IF;
  END IF;

  IF v_issue_id IS NOT NULL AND v_type = 'paddy_silo' THEN
    -- What this issue already has on this silo counts first, so records meant for another
    -- container are not pulled in.
    SELECT COALESCE(SUM(pr.paddy_used_qtl), 0) INTO v_assigned_qtl
    FROM public.production_runs pr
    WHERE pr.paddy_issued_for_production_id = v_issue_id AND pr.paddy_silo_id = silo_id;
    FOR v_run IN
      SELECT pr.id, pr.paddy_used_qtl
      FROM public.production_runs pr
      WHERE pr.paddy_issued_for_production_id = v_issue_id
        AND pr.paddy_silo_id IS NULL
      ORDER BY pr.created_at
    LOOP
      EXIT WHEN v_assigned_qtl >= COALESCE(v_loaded, 0);
      UPDATE public.production_runs pr
      SET paddy_silo_id = silo_id
      WHERE pr.id = v_run.id;
      v_assigned_qtl := v_assigned_qtl + COALESCE(v_run.paddy_used_qtl, 0);
    END LOOP;
    -- A paddy silo counts the issue's production records, so the difference is its own movement.
    IF v_qty_qtl < v_loaded THEN
      INSERT INTO public.drying_events(paddy_silo_id, qty, status, created_at, unloaded_at, process, variety, paddy_issued_for_production_id)
      VALUES (silo_id, v_loaded - v_qty_qtl, 'unloaded', now(), now(),
        NULLIF(trim(COALESCE(v_process, '')), ''), NULLIF(trim(COALESCE(v_variety, '')), ''), v_issue_id);
    ELSIF v_qty_qtl > v_loaded THEN
      INSERT INTO public.drying_events(unload_silo_id, qty, status, created_at, unloaded_at, process, variety, paddy_issued_for_production_id)
      VALUES (silo_id, v_qty_qtl - v_loaded, 'unloaded', now(), now(),
        NULLIF(trim(COALESCE(v_process, '')), ''), NULLIF(trim(COALESCE(v_variety, '')), ''), v_issue_id);
    END IF;
  END IF;
END;
$function$;
REVOKE EXECUTE ON FUNCTION public.complete_silo_loading(uuid, uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.complete_silo_loading(uuid, uuid) TO authenticated, service_role;


-- ===== 45_drop_unguarded_silo_loading.sql =====
-- The one-argument version had no staff, lock or capacity check and nothing calls it.
-- complete_silo_loading(silo_id, expected_issue_id DEFAULT NULL) is the guarded one and
-- now also answers a call that names only the silo.
DROP FUNCTION IF EXISTS public.complete_silo_loading(uuid);

-- ===== 46_intake_unload_checks.sql =====
-- Paddy Intake: unload start and completion checks.
-- 1. start_direct_to_plant_unload refuses a busy place (any activity, a running dryer, a
--    cooking cooker or boiler), a place held by another movement, and counts grain already
--    on its way in when working out the room left.
-- 2. complete_paddy_intake checks staff, refuses a second completion, and saves the purchase
--    rate and the godown arrival plans inside the same transaction.
-- 3. assert_storage_locations_available names the place instead of printing its id.

CREATE OR REPLACE FUNCTION public.assert_storage_locations_available(p_storage_place_ids uuid[])
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_name text;
BEGIN
  SELECT COALESCE(sp.name, held.storage_place_id::text) INTO v_name
  FROM public.storage_location_locks AS held
  LEFT JOIN public.storage_places AS sp ON sp.id = held.storage_place_id
  WHERE held.storage_place_id = ANY(p_storage_place_ids)
  LIMIT 1;
  IF v_name IS NOT NULL THEN
    RAISE EXCEPTION '% is already involved in an active movement', v_name;
  END IF;
  RETURN true;
END;
$function$;

CREATE OR REPLACE FUNCTION public.start_direct_to_plant_unload(p_intake_id uuid, p_place_ids uuid[], p_batti_id uuid DEFAULT NULL::uuid, p_process text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_intake public.paddy_intakes%ROWTYPE;
  v_batch public.paddy_batches%ROWTYPE;
  v_place public.storage_places%ROWTYPE;
  v_process text := NULLIF(lower(trim(COALESCE(p_process, ''))), '');
  v_phase text;
  v_left numeric;
  v_free numeric;
  v_take numeric;
  v_dests jsonb := '[]'::jsonb;
  v_names text[] := ARRAY[]::text[];
  v_first uuid;
  v_id uuid;
BEGIN
  IF NOT public.is_staff(auth.uid()) THEN
    RAISE EXCEPTION 'Only mill staff can start an unload';
  END IF;
  SELECT * INTO v_intake FROM public.paddy_intakes WHERE id = p_intake_id FOR UPDATE;
  IF v_intake.id IS NULL THEN RAISE EXCEPTION 'Paddy intake not found'; END IF;
  IF v_intake.unload_completed_at IS NOT NULL THEN RAISE EXCEPTION 'This unload is already completed'; END IF;
  IF v_intake.unload_started_at IS NOT NULL THEN RAISE EXCEPTION 'Unloading has already started for this truck'; END IF;
  SELECT * INTO v_batch FROM public.paddy_batches WHERE id = v_intake.batch_id FOR UPDATE;
  IF v_batch.id IS NULL THEN RAISE EXCEPTION 'Paddy batch not found'; END IF;
  IF v_batch.storage_choice = 'stored' THEN RAISE EXCEPTION 'This truck is stored directly, not sent to the plant'; END IF;
  IF v_process IS NULL THEN RAISE EXCEPTION 'Select the actual process before starting unload'; END IF;
  IF COALESCE(array_length(p_place_ids, 1), 0) = 0 THEN RAISE EXCEPTION 'Select where to unload'; END IF;

  v_left := COALESCE(v_intake.gross_weight_qtl, 0);
  FOREACH v_id IN ARRAY p_place_ids LOOP
    EXIT WHEN v_left <= 0.0001;
    CONTINUE WHEN v_dests @> jsonb_build_array(jsonb_build_object('place_id', v_id));
    SELECT * INTO v_place FROM public.storage_places WHERE id = v_id FOR UPDATE;
    IF v_place.id IS NULL THEN RAISE EXCEPTION 'Selected storage location was not found'; END IF;
    -- The same reading of "busy" as the cards: the activity, else the drying status.
    v_phase := lower(trim(COALESCE(NULLIF(trim(COALESCE(v_place.activity_status, '')), ''), v_place.drying_status, '')));
    IF v_phase NOT IN ('', 'holding', 'empty', 'available') THEN
      RAISE EXCEPTION '% is busy (%). Wait until it is free.', v_place.name, replace(v_phase, '_', ' ');
    END IF;
    IF v_place.type = 'dryer' AND v_place.dryer_operating_status = 'running' THEN
      RAISE EXCEPTION '% is busy (drying). Wait until it is free.', v_place.name;
    END IF;
    IF v_place.type IN ('cooker', 'boiler') AND EXISTS (
      SELECT 1 FROM public.cooker_operations AS op WHERE op.cooker_id = v_place.id AND op.status = 'cooking'
    ) THEN
      RAISE EXCEPTION '% is busy (running). Wait until it is free.', v_place.name;
    END IF;
    IF EXISTS (SELECT 1 FROM public.storage_location_locks AS held WHERE held.storage_place_id = v_place.id) THEN
      RAISE EXCEPTION '% is part of another movement that is not finished yet', v_place.name;
    END IF;
    -- Grain already on its way in takes its room too.
    v_free := CASE WHEN v_place.capacity IS NULL THEN v_left
      ELSE GREATEST(0, v_place.capacity - COALESCE(v_place.quantity, 0) - COALESCE(v_place.loading_qty_qtl, 0)) END;
    v_take := round(LEAST(v_left, v_free), 3);
    CONTINUE WHEN v_take <= 0;
    UPDATE public.storage_places
    SET activity_status = 'loading', loading_started_at = now(), loading_started_by = auth.uid(),
        loading_issue_id = NULL, loading_qty_qtl = COALESCE(loading_qty_qtl, 0) + v_take, loading_batti_id = p_batti_id,
        loading_process = v_process, loading_variety = NULLIF(trim(COALESCE(v_batch.variety, '')), '')
    WHERE id = v_id;
    v_dests := v_dests || jsonb_build_array(jsonb_build_object('place_id', v_id, 'quantity', v_take));
    v_names := v_names || v_place.name;
    v_first := COALESCE(v_first, v_id);
    v_left := v_left - v_take;
  END LOOP;
  IF v_left > 0.0001 THEN
    RAISE EXCEPTION 'The selected places cannot hold this truck: % ton has nowhere to go. Select more places.', round(v_left, 3);
  END IF;

  UPDATE public.paddy_intakes
  SET unload_started_at = now(), batti_id = p_batti_id, paddy_silo_id = v_first, unload_destinations = v_dests
  WHERE id = p_intake_id;
  UPDATE public.paddy_batches
  SET process = v_process, location = array_to_string(v_names, ', ')
  WHERE id = v_batch.id;
  RETURN v_dests;
END;
$function$;

DROP FUNCTION IF EXISTS public.complete_paddy_intake(uuid, numeric, numeric, text, integer, text, text, text, uuid, uuid, uuid, text);

CREATE OR REPLACE FUNCTION public.complete_paddy_intake(p_intake_id uuid, p_tare numeric, p_deduction numeric, p_bag_size text DEFAULT NULL::text, p_number_of_bags integer DEFAULT NULL::integer, p_lot_number text DEFAULT NULL::text, p_remarks text DEFAULT NULL::text, p_process text DEFAULT 'raw rice'::text, p_batti_id uuid DEFAULT NULL::uuid, p_paddy_silo_id uuid DEFAULT NULL::uuid, p_start_location_id uuid DEFAULT NULL::uuid, p_storage_image_url text DEFAULT NULL::text, p_purchase_rate numeric DEFAULT NULL::numeric, p_set_purchase_rate boolean DEFAULT false, p_godown_plans jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_intake public.paddy_intakes%ROWTYPE;
  v_batch public.paddy_batches%ROWTYPE;
  v_is_stored_direct boolean;
  v_selected_silo_id uuid;
  v_physical_qty numeric;
  v_payable_qty numeric;
  v_current_qty numeric;
  v_capacity numeric;
  v_new_issue_id uuid;
  v_batch_issue_name text;
  v_current_email text;
  -- The places chosen at Start Unloading; when present they replace the single silo below.
  v_dests jsonb;
  v_many boolean;
  v_dest record;
  v_count integer;
  v_left numeric;
  v_take numeric;
  v_received numeric;
  v_landed jsonb := '[]'::jsonb;
  v_extra numeric := 0;
  v_place_name text;
  v_store_id uuid;
  v_store_type text;
  v_lot text;
  v_plan jsonb;
BEGIN
  IF NOT public.is_staff(auth.uid()) THEN
    RAISE EXCEPTION 'Only mill staff can complete an unload';
  END IF;

  SELECT * INTO v_intake
  FROM public.paddy_intakes
  WHERE id = p_intake_id
  FOR UPDATE;

  IF v_intake.id IS NULL THEN
    RAISE EXCEPTION 'Paddy intake not found';
  END IF;
  IF v_intake.unload_completed_at IS NOT NULL THEN
    RAISE EXCEPTION 'This unload is already completed';
  END IF;

  SELECT * INTO v_batch
  FROM public.paddy_batches
  WHERE id = v_intake.batch_id
  FOR UPDATE;

  IF v_batch.id IS NULL THEN
    RAISE EXCEPTION 'Paddy batch not found';
  END IF;

  v_physical_qty := GREATEST(0, COALESCE(v_intake.gross_weight_qtl, 0) - COALESCE(p_tare, 0));

  -- What goes into each godown (lot, product, variety) is saved in this same step, so a
  -- completion that fails leaves no plan behind.
  IF p_godown_plans IS NOT NULL AND jsonb_typeof(p_godown_plans) = 'array' THEN
    FOR v_plan IN SELECT value FROM jsonb_array_elements(p_godown_plans) LOOP
      PERFORM public.plan_godown_arrival(
        (v_plan->>'godown_id')::uuid,
        v_plan->>'lot_number',
        COALESCE(NULLIF(v_plan->>'product', ''), 'paddy')::public.product_type,
        v_plan->>'variety',
        COALESCE(NULLIF(v_plan->>'quantity', '')::numeric, v_physical_qty),
        v_batch.id,
        COALESCE(NULLIF(v_plan->>'source', ''), 'Truck intake')
      );
    END LOOP;
  END IF;
  v_payable_qty := GREATEST(0, v_physical_qty - COALESCE(p_deduction, 0));
  v_is_stored_direct := v_batch.storage_choice = 'stored';
  v_dests := v_intake.unload_destinations;
  v_many := NOT v_is_stored_direct AND v_dests IS NOT NULL
    AND jsonb_typeof(v_dests) = 'array' AND jsonb_array_length(v_dests) > 0;
  v_selected_silo_id := CASE
    WHEN v_is_stored_direct THEN p_paddy_silo_id
    WHEN v_many THEN v_intake.paddy_silo_id
    ELSE COALESCE(p_paddy_silo_id, p_start_location_id)
  END;

  UPDATE public.paddy_batches
  SET net_quantity_qtl = v_physical_qty,
      remaining_qtl = v_physical_qty,
      status = CASE
        WHEN v_batch.storage_choice IN ('drying', 'direct_production') THEN 'in_production'::batch_status
        ELSE 'available'::batch_status
      END,
      storage_image_url = p_storage_image_url,
      bag_size = p_bag_size
  WHERE id = v_batch.id;

  UPDATE public.paddy_intakes
  SET tare_weight_qtl = COALESCE(p_tare, 0),
      deduction_qtl = COALESCE(p_deduction, 0),
      net_quantity_qtl = v_physical_qty,
      bag_size = p_bag_size,
      number_of_bags = p_number_of_bags,
      lot_number = NULLIF(trim(COALESCE(p_lot_number, '')), ''),
      remarks = p_remarks,
      -- The rate is saved with the completion, never ahead of it.
      purchase_rate_qtl = CASE WHEN p_set_purchase_rate THEN p_purchase_rate ELSE purchase_rate_qtl END,
      unload_completed_at = now(),
      batti_id = p_batti_id,
      paddy_silo_id = CASE WHEN v_is_stored_direct THEN p_paddy_silo_id ELSE v_selected_silo_id END
  WHERE id = p_intake_id;

  IF NOT v_is_stored_direct AND NOT v_many AND v_selected_silo_id IS NOT NULL THEN
    SELECT quantity, capacity INTO v_current_qty, v_capacity
    FROM public.storage_places
    WHERE id = v_selected_silo_id
    FOR UPDATE;

    IF v_current_qty IS NULL THEN
      RAISE EXCEPTION 'Selected paddy silo was not found';
    END IF;

    IF v_capacity IS NOT NULL AND v_current_qty + v_physical_qty > v_capacity THEN
      RAISE EXCEPTION 'Selected paddy silo does not have enough remaining capacity to accept this unload';
    END IF;

    UPDATE public.storage_places
    SET quantity = v_current_qty + v_physical_qty,
        activity_status = 'holding',
        loaded_at = now(),
        loading_qty_qtl = NULL,
        loading_started_at = NULL,
        loading_batti_id = NULL
    WHERE id = v_selected_silo_id;
  END IF;

  -- A Stored Directly truck: the place it was unloaded into stops loading and now holds the
  -- weighed quantity, kept by lot. Issuing the batch from Batches takes it out again
  -- (sync_stored_stock_on_issue).
  IF v_is_stored_direct THEN
    v_store_id := COALESCE(p_paddy_silo_id, p_start_location_id, v_intake.paddy_silo_id);
    IF v_store_id IS NOT NULL THEN
      SELECT sp.type INTO v_store_type FROM public.storage_places sp WHERE sp.id = v_store_id FOR UPDATE;
    END IF;
    IF v_store_type IS NOT NULL THEN
      UPDATE public.storage_places sp
      SET quantity = COALESCE(sp.quantity, (
            SELECT SUM(lot.quantity_qtl) FROM public.godown_lot_inventory AS lot WHERE lot.godown_id = sp.id
          ), 0) + v_physical_qty,
          activity_status = 'holding',
          loaded_at = now(),
          loading_completed_by = auth.uid(),
          loading_qty_qtl = NULL, loading_issue_id = NULL, loading_batti_id = NULL,
          loading_started_at = NULL, loading_started_by = NULL
      WHERE sp.id = v_store_id;
      UPDATE public.storage_places sp SET activity_status = NULL
      WHERE sp.id = v_store_id AND COALESCE(sp.quantity, 0) <= 0;
      IF v_physical_qty > 0 THEN
        v_lot := COALESCE(NULLIF(trim(COALESCE(p_lot_number, '')), ''), '—');
        INSERT INTO public.godown_lots (lot_number, storage_place_id, batch_id, quantity)
        VALUES (v_lot, v_store_id, v_batch.id, v_physical_qty);
        IF v_store_type IN ('godown', 'godown_silos') THEN
          INSERT INTO public.godown_lot_inventory (godown_id, lot_number, quantity_qtl)
          VALUES (v_store_id, v_lot, v_physical_qty)
          ON CONFLICT (godown_id, lot_number) DO UPDATE
          SET quantity_qtl = godown_lot_inventory.quantity_qtl + EXCLUDED.quantity_qtl, updated_at = now();
        END IF;
      END IF;
    END IF;
  END IF;

  IF v_batch.storage_choice IN ('drying', 'direct_production') THEN
    SELECT email INTO v_current_email FROM public.profiles WHERE id = auth.uid();

    SELECT public.get_next_input_batch_name() INTO v_batch_issue_name;
    IF v_batch_issue_name IS NULL OR trim(v_batch_issue_name) = '' THEN
      v_batch_issue_name := 'INPUT BATCH 1';
    END IF;

    UPDATE public.paddy_batches
    SET remaining_qtl = GREATEST(0, v_physical_qty - v_physical_qty),
        status = 'in_production'::batch_status
    WHERE id = v_batch.id;

    INSERT INTO public.paddy_issued_for_production (
      batch_id,
      issued_qty,
      issued_date,
      issue_name,
      issued_by_email,
      issued_at,
      process,
      auto_issued
    )
    VALUES (
      v_batch.id,
      v_physical_qty,
      now(),
      v_batch_issue_name,
      v_current_email,
      now(),
      COALESCE(p_process, 'raw rice'),
      true
    )
    RETURNING id INTO v_new_issue_id;

    IF p_paddy_silo_id IS NOT NULL AND NOT v_is_stored_direct AND NOT v_many THEN
      INSERT INTO public.drying_events (
        dryer_id,
        paddy_silo_id,
        unload_silo_id,
        qty,
        status,
        created_at,
        paddy_issued_for_production_id
      )
      VALUES (
        NULL,
        NULL,
        p_paddy_silo_id,
        v_physical_qty,
        'issued_to_production',
        now(),
        v_new_issue_id
      );
    END IF;

    PERFORM public.record_input_batch_event(
      v_new_issue_id,
      'issued_to_production',
      'Issued to production: ' || COALESCE(v_batch.batch_number::text, 'batch') || ' — ' || v_physical_qty,
      jsonb_build_object(
        'issue_name', v_batch_issue_name,
        'issued_qty', v_physical_qty,
        'batch_id', v_batch.id,
        'batch_number', v_batch.batch_number
      )
    );
  END IF;

  -- The weighed quantity fills the chosen places in the order they were picked; the last one
  -- takes whatever is left. Each place then receives it less its deductions, plus its additions.
  IF v_many THEN
    v_left := v_physical_qty;
    v_count := jsonb_array_length(v_dests);
    FOR v_dest IN
      SELECT (item.value->>'place_id')::uuid AS place_id,
             COALESCE((item.value->>'quantity')::numeric, 0) AS reserved,
             item.ordinality AS position
      FROM jsonb_array_elements(v_dests) WITH ORDINALITY AS item(value, ordinality)
      ORDER BY item.ordinality
    LOOP
      v_take := CASE WHEN v_dest.position = v_count THEN v_left ELSE LEAST(v_left, v_dest.reserved) END;
      v_take := GREATEST(0, round(v_take, 3));
      v_left := v_left - v_take;
      v_received := v_take;
      IF v_take > 0 THEN
        v_received := public.take_transfer_adjustments('direct_to_plant', p_intake_id, v_dest.place_id, v_take,
          jsonb_build_object('paddy_issued_for_production_id', v_new_issue_id));
      END IF;
      -- An addition must still fit: the place was only reserved for what the truck carried.
      SELECT sp.name, sp.capacity, COALESCE(sp.quantity, 0) INTO v_place_name, v_capacity, v_current_qty
      FROM public.storage_places sp WHERE sp.id = v_dest.place_id FOR UPDATE;
      IF v_capacity IS NOT NULL AND v_current_qty + v_received > v_capacity + 0.0005 THEN
        RAISE EXCEPTION '% cannot take % ton: only % ton of space is left there. Reduce the addition.',
          COALESCE(v_place_name, 'The selected place'), round(v_received, 3),
          round(GREATEST(0, v_capacity - v_current_qty), 3);
      END IF;
      v_extra := v_extra + (v_received - v_take);
      PERFORM public.land_intake_in_place(
        v_dest.place_id, v_new_issue_id, v_batch.id, v_received,
        COALESCE(p_process, v_batch.process::text, 'raw rice'), v_batch.variety, p_lot_number
      );
      v_landed := v_landed || jsonb_build_array(jsonb_build_object(
        'place_id', v_dest.place_id, 'quantity', v_received, 'reserved', v_dest.reserved,
        'sent', v_take, 'received', v_received));
    END LOOP;
    -- From here on the truck's places show what each one really received, not the gross reserved.
    UPDATE public.paddy_intakes SET unload_destinations = v_landed WHERE id = p_intake_id;
    IF v_extra <> 0 AND v_batch.storage_choice <> 'direct_production' THEN
      UPDATE public.inventory SET quantity_qtl = quantity_qtl + v_extra, updated_at = now() WHERE product = 'paddy';
    END IF;
  END IF;

  RETURN jsonb_build_object(
    'intake_id', v_intake.id,
    'batch_id', v_batch.id,
    'selected_silo_id', v_selected_silo_id,
    'physical_quantity', v_physical_qty,
    'payable_quantity', v_payable_qty,
    'issued_id', v_new_issue_id,
    'destinations', v_landed
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.complete_paddy_intake(uuid, numeric, numeric, text, integer, text, text, text, uuid, uuid, uuid, text, numeric, boolean, jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.complete_paddy_intake(uuid, numeric, numeric, text, integer, text, text, text, uuid, uuid, uuid, text, numeric, boolean, jsonb) TO authenticated, service_role;


-- ===== 47_paddy_batch_issue.sql =====
-- Paddy Batches: issue from one batch in a single step, and show the next
-- input batch name without using it up.

-- The name the next issue will get. get_next_input_batch_name() takes the
-- number; this one only reads it, so opening the popup never skips a number.
CREATE OR REPLACE FUNCTION public.peek_next_input_batch_name()
RETURNS text
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
  SELECT 'INPUT BATCH ' || (CASE WHEN s.is_called THEN s.last_value + 1 ELSE s.last_value END)
  FROM public.paddy_issue_batch_seq AS s
  WHERE public.is_staff(auth.uid())
$function$;

REVOKE ALL ON FUNCTION public.peek_next_input_batch_name() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.peek_next_input_batch_name() TO authenticated, service_role;

-- Batch Detail: take the quantity off the batch and write the issue record
-- together, so a failure leaves neither behind.
CREATE OR REPLACE FUNCTION public.issue_batch_to_production_manager(
  p_batch_id uuid,
  p_quantity numeric,
  p_notes text DEFAULT NULL
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_batch public.paddy_batches%ROWTYPE;
  v_issue_id uuid;
BEGIN
  IF NOT public.is_staff(auth.uid()) THEN
    RAISE EXCEPTION 'Only mill staff can issue paddy' USING ERRCODE = '42501';
  END IF;
  IF p_quantity IS NULL OR p_quantity <= 0 THEN
    RAISE EXCEPTION 'Enter a positive quantity';
  END IF;

  SELECT * INTO v_batch FROM public.paddy_batches WHERE id = p_batch_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Batch not found';
  END IF;
  IF p_quantity > COALESCE(v_batch.remaining_qtl, 0) THEN
    RAISE EXCEPTION 'Cannot issue more than % ton', COALESCE(v_batch.remaining_qtl, 0);
  END IF;

  UPDATE public.paddy_batches
  SET remaining_qtl = COALESCE(remaining_qtl, 0) - p_quantity,
      total_issued_qty = COALESCE(total_issued_qty, 0) + p_quantity,
      production_request_date = COALESCE(production_request_date, now()),
      status = CASE WHEN status::text = 'available' THEN 'in_production' ELSE status END
  WHERE id = p_batch_id;

  INSERT INTO public.paddy_production_issues (batch_id, quantity_qtl, notes, created_by)
  VALUES (p_batch_id, p_quantity, NULLIF(btrim(COALESCE(p_notes, '')), ''), auth.uid())
  RETURNING id INTO v_issue_id;

  RETURN v_issue_id;
END;
$function$;

REVOKE ALL ON FUNCTION public.issue_batch_to_production_manager(uuid, numeric, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.issue_batch_to_production_manager(uuid, numeric, text) TO authenticated, service_role;


-- ===== 48_issue_lot_in_one_step.sql =====
-- Paddy Batches: issue one quantity across several batches of a lot in a single
-- step. Every batch is reduced and every issue record written together; if any
-- part fails, none of it is kept and the input batch number is not used up.
CREATE OR REPLACE FUNCTION public.issue_lot_to_production_manager(
  p_batch_ids uuid[],
  p_quantity numeric,
  p_process text DEFAULT NULL
)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_batch record;
  v_total numeric := 0;
  v_left numeric;
  v_take numeric;
  v_name text;
  v_email text;
  v_issue_id uuid;
  v_now timestamptz := now();
BEGIN
  IF NOT public.is_staff(auth.uid()) THEN
    RAISE EXCEPTION 'Only mill staff can issue paddy' USING ERRCODE = '42501';
  END IF;
  IF p_quantity IS NULL OR p_quantity <= 0 THEN
    RAISE EXCEPTION 'Enter a positive issue quantity';
  END IF;
  IF p_batch_ids IS NULL OR cardinality(p_batch_ids) = 0 THEN
    RAISE EXCEPTION 'Select a lot to issue';
  END IF;

  -- Hold every batch, always in the same order, so two people issuing at once
  -- wait for each other instead of both taking the same paddy.
  PERFORM 1 FROM public.paddy_batches
  WHERE id = ANY (p_batch_ids)
  ORDER BY id
  FOR UPDATE;

  SELECT COALESCE(sum(GREATEST(COALESCE(remaining_qtl, 0), 0)), 0) INTO v_total
  FROM public.paddy_batches
  WHERE id = ANY (p_batch_ids);

  IF v_total <= 0 THEN
    RAISE EXCEPTION 'No remaining quantity for the selected lot';
  END IF;
  IF p_quantity > v_total THEN
    RAISE EXCEPTION 'Cannot issue more than % ton remaining for this lot', round(v_total, 3);
  END IF;

  SELECT email INTO v_email FROM public.profiles WHERE id = auth.uid();

  -- Taken only after every check has passed, so a refused issue skips no number.
  v_name := 'INPUT BATCH ' || nextval('public.paddy_issue_batch_seq');
  v_left := p_quantity;

  FOR v_batch IN
    SELECT id, batch_number, remaining_qtl
    FROM public.paddy_batches
    WHERE id = ANY (p_batch_ids) AND COALESCE(remaining_qtl, 0) > 0
    ORDER BY remaining_qtl DESC, id
  LOOP
    EXIT WHEN v_left <= 0;
    v_take := LEAST(v_batch.remaining_qtl, v_left);

    UPDATE public.paddy_batches
    SET remaining_qtl = GREATEST(0, remaining_qtl - v_take),
        status = CASE WHEN status::text = 'available' THEN 'in_production' ELSE status END
    WHERE id = v_batch.id;

    INSERT INTO public.paddy_issued_for_production
      (batch_id, issued_qty, issued_date, issue_name, issued_by, issued_by_email, issued_at, process)
    VALUES
      (v_batch.id, v_take, v_now, v_name, auth.uid(), v_email, v_now,
       NULLIF(btrim(COALESCE(p_process, '')), ''))
    RETURNING id INTO v_issue_id;

    INSERT INTO public.input_batch_timeline
      (paddy_issued_id, action, actor_id, actor_email, summary, details)
    VALUES
      (v_issue_id, 'issued_to_production', auth.uid(), v_email,
       'Issued to production: ' || v_batch.batch_number || ' — '
         || trim(to_char(v_take, 'FM999999990.000')) || ' ton',
       jsonb_build_object(
         'issue_name', v_name,
         'issued_qty', v_take,
         'batch_id', v_batch.id,
         'batch_number', v_batch.batch_number));

    v_left := v_left - v_take;
  END LOOP;

  IF v_left > 0 THEN
    RAISE EXCEPTION 'Could not issue the full quantity; nothing was issued';
  END IF;

  RETURN v_name;
END;
$function$;

REVOKE ALL ON FUNCTION public.issue_lot_to_production_manager(uuid[], numeric, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.issue_lot_to_production_manager(uuid[], numeric, text) TO authenticated, service_role;


-- ===== 47_issue_to_production_godown_plans.sql =====
-- Issue to Production saves its godown plans in the same step as the issue.
DROP FUNCTION IF EXISTS public.start_issue_to_production(jsonb, date, uuid, text, text);

CREATE OR REPLACE FUNCTION public.start_issue_to_production(p_shares jsonb, p_run_date date, p_batti_id uuid, p_process text, p_variety text, p_godown_plans jsonb DEFAULT NULL::jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_place record;
  v_share record;
  v_issue public.paddy_issued_for_production;
  v_type text;
  v_plan jsonb;
BEGIN
  IF NOT public.is_staff(auth.uid()) THEN
    RAISE EXCEPTION 'Only mill staff can issue to production';
  END IF;
  IF jsonb_typeof(p_shares) IS DISTINCT FROM 'array' OR jsonb_array_length(p_shares) = 0 THEN
    RAISE EXCEPTION 'Choose where the paddy goes';
  END IF;
  IF EXISTS (
    SELECT 1 FROM jsonb_array_elements(p_shares) AS share
    WHERE COALESCE(NULLIF(share->>'quantity', '')::numeric, 0) <= 0
       OR NULLIF(share->>'place_id', '') IS NULL OR NULLIF(share->>'issue_id', '') IS NULL
  ) THEN
    RAISE EXCEPTION 'Every part of the issue needs a place, an input batch and a quantity';
  END IF;

  -- Every place first, in a fixed order, so nothing is saved when one cannot take its share.
  FOR v_place IN
    SELECT (share->>'place_id')::uuid AS place_id, SUM((share->>'quantity')::numeric) AS quantity
    FROM jsonb_array_elements(p_shares) AS share
    GROUP BY 1 ORDER BY 1
  LOOP
    PERFORM public.assert_place_can_receive_load(v_place.place_id, v_place.quantity);
  END LOOP;

  FOR v_share IN
    SELECT (share->>'issue_id')::uuid AS issue_id, (share->>'place_id')::uuid AS place_id,
           (share->>'quantity')::numeric AS quantity
    FROM jsonb_array_elements(p_shares) WITH ORDINALITY AS item(share, position)
    ORDER BY position
  LOOP
    SELECT * INTO v_issue FROM public.paddy_issued_for_production WHERE id = v_share.issue_id FOR UPDATE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Input batch not found';
    END IF;
    IF v_share.quantity > COALESCE(v_issue.issued_qty, 0) - COALESCE(v_issue.used_qty, 0) + 0.0001 THEN
      RAISE EXCEPTION 'Only % ton is left in %',
        round(GREATEST(COALESCE(v_issue.issued_qty, 0) - COALESCE(v_issue.used_qty, 0), 0), 3),
        COALESCE(v_issue.issue_name, 'this input batch');
    END IF;
    SELECT sp.type INTO v_type FROM public.storage_places AS sp WHERE sp.id = v_share.place_id;
    INSERT INTO public.production_runs(
      run_date, batch_id, paddy_issued_for_production_id, paddy_silo_id, batti_id, process,
      paddy_used_qtl, rice_qtl, bran_qtl, broken_rice_qtl, husk_qtl, notes, created_by
    ) VALUES (
      COALESCE(p_run_date, CURRENT_DATE), v_issue.batch_id, v_issue.id,
      -- Only a paddy silo reads its lots from this record; other kinds get an arrival in the
      -- movement record when the load is completed.
      CASE WHEN v_type = 'paddy_silo' THEN v_share.place_id ELSE NULL END,
      p_batti_id,
      COALESCE(NULLIF(trim(COALESCE(v_issue.process, '')), ''), NULLIF(trim(COALESCE(p_process, '')), ''), 'raw rice'),
      v_share.quantity, 0, 0, 0, 0, NULL, auth.uid()
    );
  END LOOP;

  -- Each place is marked with the input batch that sends it the most.
  FOR v_place IN
    SELECT DISTINCT ON (totals.place_id) totals.place_id, totals.issue_id,
           SUM(totals.quantity) OVER (PARTITION BY totals.place_id) AS quantity
    FROM (
      SELECT (share->>'place_id')::uuid AS place_id, (share->>'issue_id')::uuid AS issue_id,
             SUM((share->>'quantity')::numeric) AS quantity
      FROM jsonb_array_elements(p_shares) AS share
      GROUP BY 1, 2
    ) AS totals
    ORDER BY totals.place_id, totals.quantity DESC, totals.issue_id
  LOOP
    UPDATE public.storage_places AS sp
    SET activity_status = 'loading',
        loading_started_at = now(),
        loading_issue_id = v_place.issue_id,
        loading_qty_qtl = v_place.quantity,
        loading_batti_id = p_batti_id,
        loading_process = NULLIF(trim(COALESCE(p_process, '')), ''),
        loading_variety = NULLIF(trim(COALESCE(p_variety, '')), ''),
        loading_started_by = auth.uid()
    WHERE sp.id = v_place.place_id;
  END LOOP;

  -- What goes into each godown (lot, product, variety) is saved in this same step, so an
  -- issue that is refused leaves no plan behind.
  IF p_godown_plans IS NOT NULL AND jsonb_typeof(p_godown_plans) = 'array' THEN
    FOR v_plan IN SELECT value FROM jsonb_array_elements(p_godown_plans) LOOP
      PERFORM public.plan_godown_arrival(
        (v_plan->>'godown_id')::uuid,
        v_plan->>'lot_number',
        COALESCE(NULLIF(v_plan->>'product', ''), 'paddy')::public.product_type,
        v_plan->>'variety',
        COALESCE(NULLIF(v_plan->>'quantity', '')::numeric, 0),
        NULLIF(v_plan->>'paddy_batch_id', '')::uuid,
        COALESCE(NULLIF(v_plan->>'source', ''), 'Issue to Production')
      );
    END LOOP;
  END IF;
END;
$function$;

REVOKE ALL ON FUNCTION public.start_issue_to_production(jsonb, date, uuid, text, text, jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.start_issue_to_production(jsonb, date, uuid, text, text, jsonb) TO authenticated, service_role;


-- ===== 49_plant_dryer_checks.sql =====
-- Plant: staff checks, room-left checks and live status kept on Dryer issue and unload;
-- godown details saved in the same step as the unload that needs them.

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

CREATE OR REPLACE FUNCTION public.complete_unload_batch(p_active_batch_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_active_batch record;
  v_batch public.dried_plant_batches;
  v_dryer_id uuid;
  v_unload_quantity numeric(12,3);
  v_total_allocated numeric(12,3) := 0;
  v_new_unloaded numeric(12,3);
  v_new_remaining numeric(12,3);
  v_allocation record;
  v_target_silo record;
  v_source_issue_id uuid;
  v_plant_batch_id uuid;
  v_batch_process text;
  v_batch_variety text;
  v_event_at timestamptz := now();
  v_net numeric(12,3);
  v_place public.storage_places;
BEGIN
  IF NOT public.is_staff(auth.uid()) THEN
    RAISE EXCEPTION 'Only mill staff can do this';
  END IF;
  SELECT * INTO v_active_batch
  FROM public.active_unload_batches
  WHERE id = p_active_batch_id AND status = 'transfer_pending'
  FOR UPDATE;
  IF v_active_batch.id IS NULL THEN
    RAISE EXCEPTION 'Active unload batch not found or already completed';
  END IF;

  SELECT batch.* INTO v_batch
  FROM public.dried_plant_batches AS batch
  WHERE batch.id = v_active_batch.dried_plant_batch_id
  FOR UPDATE;

  v_dryer_id := v_active_batch.dryer_id;
  v_unload_quantity := v_active_batch.unload_quantity;

  SELECT COALESCE(SUM(quantity), 0) INTO v_total_allocated
  FROM public.active_unload_destinations
  WHERE active_unload_batch_id = p_active_batch_id;
  IF ABS(v_total_allocated - v_unload_quantity) > 0.0001 THEN
    RAISE EXCEPTION 'Allocation total (%) does not match unload quantity (%)', v_total_allocated, v_unload_quantity;
  END IF;

  v_new_unloaded := COALESCE(v_batch.unloaded_quantity, 0) + v_total_allocated;
  IF v_new_unloaded > COALESCE(v_batch.total_quantity, 0) + 0.0001 THEN
    RAISE EXCEPTION 'Cannot unload more than the batch holds';
  END IF;
  v_new_remaining := GREATEST(0, COALESCE(v_batch.total_quantity, 0) - v_new_unloaded);

  SELECT source.plant_batch_id INTO v_plant_batch_id
  FROM public.dried_plant_batch_sources AS source
  WHERE source.dried_plant_batch_id = v_batch.id AND source.plant_batch_id IS NOT NULL
  ORDER BY source.created_at, source.id
  LIMIT 1;

  SELECT issue.id INTO v_source_issue_id
  FROM public.dried_plant_batch_sources AS source
  JOIN public.plant_batch_source_allocations AS allocation ON allocation.plant_batch_id = source.plant_batch_id
  JOIN public.paddy_issued_for_production AS issue ON issue.id = allocation.source_issue_id
  WHERE source.dried_plant_batch_id = v_batch.id
  ORDER BY allocation.created_at
  LIMIT 1;

  v_batch_process := NULLIF(trim(COALESCE(v_batch.process, '')), '');
  v_batch_variety := NULLIF(trim(COALESCE(v_batch.variety, '')), '');
  IF v_batch_process IS NULL OR v_batch_variety IS NULL OR v_source_issue_id IS NULL THEN
    SELECT COALESCE(v_source_issue_id, de.paddy_issued_for_production_id),
           COALESCE(v_batch_process, NULLIF(trim(de.process), '')),
           COALESCE(v_batch_variety, NULLIF(trim(de.variety), ''))
    INTO v_source_issue_id, v_batch_process, v_batch_variety
    FROM public.dried_plant_batch_sources dpbs
    JOIN public.drying_events de ON de.plant_batch_id = dpbs.plant_batch_id
    WHERE dpbs.dried_plant_batch_id = v_batch.id
    ORDER BY (de.paddy_issued_for_production_id IS NULL), de.created_at
    LIMIT 1;
  END IF;

  FOR v_allocation IN
    SELECT aud.id, aud.target_silo_id, aud.quantity, aud.lot_number
    FROM public.active_unload_destinations aud
    WHERE aud.active_unload_batch_id = p_active_batch_id
    ORDER BY aud.created_at, aud.id
  LOOP
    -- What arrives after the deductions and additions entered on the active batch.
    v_net := public.take_transfer_adjustments('dryer_unload', p_active_batch_id, v_allocation.target_silo_id, v_allocation.quantity,
      jsonb_build_object('source_place_id', v_dryer_id, 'dried_plant_batch_id', v_batch.id));
    -- Last check of the room left, after the deductions and additions.
    SELECT * INTO v_place FROM public.storage_places WHERE id = v_allocation.target_silo_id FOR UPDATE;
    IF v_place.capacity IS NOT NULL
       AND COALESCE(v_place.quantity, 0) + v_net > v_place.capacity + 0.0001 THEN
      RAISE EXCEPTION '% has room for only % ton. Lower the quantity or cancel this unload.', v_place.name,
        round(GREATEST(v_place.capacity - COALESCE(v_place.quantity, 0), 0), 3);
    END IF;
    UPDATE public.storage_places
    SET quantity = COALESCE(quantity, 0) + v_net,
        -- Another load still on its way in, grain still leaving, or a running dryer keeps its status.
        activity_status = CASE
          WHEN COALESCE(loading_qty_qtl, 0) - v_allocation.quantity > 0.0001 THEN 'loading'
          WHEN COALESCE(unloading_qty, 0) > 0.0001 THEN 'unloading'
          WHEN type = 'dryer' AND dryer_operating_status = 'running' THEN activity_status
          ELSE 'holding'
        END,
        loaded_at = v_event_at,
        loading_qty_qtl = GREATEST(0, COALESCE(loading_qty_qtl, 0) - v_allocation.quantity),
        loading_process = COALESCE(v_batch_process, loading_process),
        loading_variety = COALESCE(v_batch_variety, loading_variety),
        drying_status = CASE
          WHEN COALESCE(unloading_qty, 0) > 0.0001
            OR (type = 'dryer' AND dryer_operating_status = 'running') THEN drying_status
          ELSE 'holding'
        END
    WHERE id = v_allocation.target_silo_id
    RETURNING * INTO v_target_silo;

    IF v_target_silo.type IN ('godown', 'godown_silos') THEN
      INSERT INTO public.godown_lot_inventory (godown_id, lot_number, quantity_qtl)
      VALUES (v_allocation.target_silo_id, COALESCE(v_allocation.lot_number, '—'), v_net)
      ON CONFLICT (godown_id, lot_number) DO UPDATE
      SET quantity_qtl = godown_lot_inventory.quantity_qtl + EXCLUDED.quantity_qtl,
          updated_at = v_event_at;
    END IF;

    -- Movement record the Silos and Plant screens read: dried paddy arrived in this silo.
    INSERT INTO public.drying_events (
      dryer_id, paddy_silo_id, unload_silo_id, qty, status, created_at, unloaded_at,
      paddy_issued_for_production_id, process, variety, plant_batch_id, dried_plant_batch_id
    ) VALUES (
      v_dryer_id, NULL, v_allocation.target_silo_id, v_net, 'unloaded',
      v_event_at, v_event_at, v_source_issue_id, v_batch_process, v_batch_variety,
      v_plant_batch_id, v_batch.id
    );

    -- Into another dryer, a cooker or a boiler: it arrives as a load that machine can start.
    PERFORM public.receive_into_machine(
      v_allocation.target_silo_id, v_net, v_dryer_id, 'dried_plant_batch', v_batch.id, v_event_at
    );
  END LOOP;

  UPDATE public.dried_plant_batches
  SET unloaded_quantity = v_new_unloaded,
      remaining_quantity = v_new_remaining,
      status = CASE WHEN v_new_remaining <= 0 THEN 'completed' ELSE 'active' END,
      transfer_pending_at = NULL,
      transfer_completed_at = v_event_at,
      completed_at = CASE WHEN v_new_remaining <= 0 THEN v_event_at ELSE completed_at END,
      updated_at = v_event_at
  WHERE id = v_batch.id;

  PERFORM public.reconcile_dryer_storage_quantity(v_dryer_id);

  UPDATE public.storage_places AS place
  SET -- Another unload still leaving this dryer, or a load on its way in, keeps its status.
      activity_status = CASE
        WHEN COALESCE(place.unloading_qty, 0) - v_total_allocated > 0.0001 THEN 'unloading'
        WHEN COALESCE(place.loading_qty_qtl, 0) > 0.0001 THEN 'loading'
        ELSE 'holding'
      END,
      drying_status = CASE
        WHEN COALESCE(place.unloading_qty, 0) - v_total_allocated > 0.0001 THEN 'unloading'
        ELSE 'holding'
      END,
      unloading_qty = GREATEST(0, COALESCE(place.unloading_qty, 0) - v_total_allocated),
      loading_process = CASE WHEN COALESCE(place.quantity, 0) <= 0 THEN NULL ELSE place.loading_process END,
      loading_variety = CASE WHEN COALESCE(place.quantity, 0) <= 0 THEN NULL ELSE place.loading_variety END
  WHERE place.id = v_dryer_id;

  UPDATE public.active_unload_batches
  SET status = 'completed', completed_at = v_event_at, updated_at = v_event_at
  WHERE id = p_active_batch_id;

  RETURN true;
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

  UPDATE public.dried_plant_batches
  SET transfer_pending_at = NULL, updated_at = now()
  WHERE id = v_active_batch.dried_plant_batch_id;

  DELETE FROM public.active_unload_destinations WHERE active_unload_batch_id = p_active_batch_id;
  DELETE FROM public.active_unload_batches WHERE id = p_active_batch_id;
  RETURN true;
END;
$function$;

CREATE OR REPLACE FUNCTION public.complete_drying_batch(p_session_id text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_silo_qty numeric;
  v_current_silo_qty numeric;
  v_event record;
  v_event_at timestamptz := now();
BEGIN
  IF NOT public.is_staff(auth.uid()) THEN
    RAISE EXCEPTION 'Only mill staff can do this';
  END IF;
  IF EXISTS (
    SELECT 1
    FROM public.drying_events de
    LEFT JOIN public.storage_places source_place
      ON source_place.id = de.paddy_silo_id
    LEFT JOIN public.storage_places destination_place
      ON destination_place.id = de.dryer_id
    WHERE de.drying_session_id = p_session_id
      AND de.status = 'issued'
      AND (
        source_place.id IS NULL
        OR source_place.drying_session_id IS DISTINCT FROM p_session_id
        OR source_place.activity_status IS DISTINCT FROM 'unloading'
        OR destination_place.id IS NULL
        OR destination_place.drying_session_id IS DISTINCT FROM p_session_id
        OR destination_place.activity_status IS DISTINCT FROM 'loading'
      )
  ) THEN
    RAISE EXCEPTION 'Drying session % is no longer the current activity for all locations', p_session_id;
  END IF;

  FOR v_event IN
    SELECT DISTINCT de.paddy_silo_id, de.dryer_id, de.qty, de.plant_batch_id
    FROM public.drying_events de
    WHERE de.drying_session_id = p_session_id
      AND de.status = 'issued'
  LOOP
    SELECT sp.quantity
    INTO v_current_silo_qty
    FROM public.storage_places sp
    WHERE sp.id = v_event.paddy_silo_id;

    v_silo_qty := v_event.qty;
    IF v_current_silo_qty < v_silo_qty THEN
      RAISE EXCEPTION 'Paddy silo % does not have enough quantity. Required: %, Available: %',
        v_event.paddy_silo_id, v_silo_qty, v_current_silo_qty;
    END IF;

    UPDATE public.storage_places sp
    SET quantity = sp.quantity - v_silo_qty,
        activity_status = CASE WHEN COALESCE(sp.loading_qty_qtl, 0) > 0.0001 THEN 'loading' ELSE 'holding' END,
        drying_status = 'holding',
        drying_completed_at = v_event_at,
        drying_completed_by = auth.uid(),
        drying_qty = NULL,
        drying_session_id = NULL,
        drying_started_at = NULL,
        drying_started_by = NULL
    WHERE sp.id = v_event.paddy_silo_id
      AND sp.drying_session_id = p_session_id
      AND sp.activity_status = 'unloading';

    UPDATE public.storage_places sp
    SET quantity = sp.quantity + v_silo_qty,
        activity_status = CASE WHEN COALESCE(sp.unloading_qty, 0) > 0.0001 THEN 'unloading' ELSE 'holding' END,
        drying_status = 'holding',
        drying_completed_at = v_event_at,
        drying_completed_by = auth.uid(),
        drying_qty = NULL
    WHERE sp.id = v_event.dryer_id
      AND sp.drying_session_id = p_session_id
      AND sp.activity_status = 'loading';

    INSERT INTO public.storage_activity_events (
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
    ) VALUES
      (
        v_event.paddy_silo_id,
        'unloaded',
        'issue_to_dryer',
        v_event.plant_batch_id,
        v_silo_qty,
        'ton',
        v_event.paddy_silo_id,
        v_event.dryer_id,
        v_event_at,
        auth.uid()
      ),
      (
        v_event.dryer_id,
        'loaded',
        'issue_to_dryer',
        v_event.plant_batch_id,
        v_silo_qty,
        'ton',
        v_event.paddy_silo_id,
        v_event.dryer_id,
        v_event_at,
        auth.uid()
      );

    UPDATE public.drying_events de
    SET status = 'unloaded',
        unloaded_at = v_event_at
    WHERE de.drying_session_id = p_session_id
      AND de.paddy_silo_id = v_event.paddy_silo_id
      AND de.dryer_id = v_event.dryer_id
      AND de.status = 'issued';
  END LOOP;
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

  IF v_total <= 0 OR v_total > v_batch.remaining_quantity THEN
    RAISE EXCEPTION 'Cooker unload quantity is invalid';
  END IF;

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
    PERFORM 1
    FROM public.storage_places
    WHERE id = v_item.destination_silo_id
      AND type IN ('paddy_silo', 'mill_paddy_silo', 'godown', 'godown_silos', 'dryer', 'cooker', 'boiler', 'rice_silo', 'final_rice_silo')
      AND id <> v_operation.cooker_id
    FOR UPDATE;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Invalid Cooker unload destination';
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


-- Start one or more Dryer unloads together with the godown details they need: all of it
-- is saved, or none of it.
CREATE OR REPLACE FUNCTION public.start_dryer_unloads(p_batches jsonb, p_godown_plans jsonb DEFAULT NULL::jsonb)
 RETURNS text[]
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_item jsonb;
  v_plan jsonb;
  v_ids text[] := ARRAY[]::text[];
BEGIN
  IF NOT public.is_staff(auth.uid()) THEN
    RAISE EXCEPTION 'Only mill staff can do this';
  END IF;
  IF jsonb_typeof(p_batches) IS DISTINCT FROM 'array' OR jsonb_array_length(p_batches) = 0 THEN
    RAISE EXCEPTION 'Choose a dryer batch to unload';
  END IF;
  FOR v_item IN SELECT value FROM jsonb_array_elements(p_batches) LOOP
    v_ids := v_ids || public.start_unload_batch(
      (v_item->>'dried_batch_id')::uuid,
      NULLIF(v_item->>'unload_quantity', '')::numeric,
      v_item->'allocations'
    );
  END LOOP;
  IF p_godown_plans IS NOT NULL AND jsonb_typeof(p_godown_plans) = 'array' THEN
    FOR v_plan IN SELECT value FROM jsonb_array_elements(p_godown_plans) LOOP
      PERFORM public.plan_godown_arrival(
        (v_plan->>'godown_id')::uuid,
        v_plan->>'lot_number',
        COALESCE(NULLIF(v_plan->>'product', ''), 'paddy')::public.product_type,
        v_plan->>'variety',
        COALESCE(NULLIF(v_plan->>'quantity', '')::numeric, 0),
        NULLIF(v_plan->>'paddy_batch_id', '')::uuid,
        COALESCE(NULLIF(v_plan->>'source', ''), 'Dryer unload')
      );
    END LOOP;
  END IF;
  RETURN v_ids;
END;
$function$;

-- Start a Cooker or Boiler unload together with the godown details it needs.
CREATE OR REPLACE FUNCTION public.start_cooker_unload(p_cooker_operation_id uuid, p_allocations jsonb, p_godown_plans jsonb DEFAULT NULL::jsonb)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_plan jsonb;
BEGIN
  IF NOT public.is_staff(auth.uid()) THEN
    RAISE EXCEPTION 'Only mill staff can do this';
  END IF;
  PERFORM public.start_unload_cooker(p_cooker_operation_id, p_allocations);
  IF p_godown_plans IS NOT NULL AND jsonb_typeof(p_godown_plans) = 'array' THEN
    FOR v_plan IN SELECT value FROM jsonb_array_elements(p_godown_plans) LOOP
      PERFORM public.plan_godown_arrival(
        (v_plan->>'godown_id')::uuid,
        v_plan->>'lot_number',
        COALESCE(NULLIF(v_plan->>'product', ''), 'paddy')::public.product_type,
        v_plan->>'variety',
        COALESCE(NULLIF(v_plan->>'quantity', '')::numeric, 0),
        NULLIF(v_plan->>'paddy_batch_id', '')::uuid,
        COALESCE(NULLIF(v_plan->>'source', ''), 'Cooker unload')
      );
    END LOOP;
  END IF;
  RETURN true;
END;
$function$;

REVOKE ALL ON FUNCTION public.start_dryer_unloads(jsonb, jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.start_dryer_unloads(jsonb, jsonb) TO authenticated, service_role;
REVOKE ALL ON FUNCTION public.start_cooker_unload(uuid, jsonb, jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.start_cooker_unload(uuid, jsonb, jsonb) TO authenticated, service_role;


-- ===== 50_godown_plans_with_move_and_mill.sql =====
-- A Silos storage move together with the godown details it needs: all saved, or none.
CREATE OR REPLACE FUNCTION public.move_stock_with_godown_plans(
  p_source_id uuid, p_destination_id uuid, p_lots jsonb,
  p_remarks text DEFAULT NULL::text, p_adjustments jsonb DEFAULT NULL::jsonb, p_godown_plans jsonb DEFAULT NULL::jsonb)
 RETURNS numeric
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_plan jsonb;
BEGIN
  IF NOT public.is_staff(auth.uid()) THEN
    RAISE EXCEPTION 'Only mill staff can do this';
  END IF;
  -- The plan is saved first because the grain lands in this same step and reads it.
  IF p_godown_plans IS NOT NULL AND jsonb_typeof(p_godown_plans) = 'array' THEN
    FOR v_plan IN SELECT value FROM jsonb_array_elements(p_godown_plans) LOOP
      PERFORM public.plan_godown_arrival(
        (v_plan->>'godown_id')::uuid,
        v_plan->>'lot_number',
        COALESCE(NULLIF(v_plan->>'product', ''), 'paddy')::public.product_type,
        v_plan->>'variety',
        COALESCE(NULLIF(v_plan->>'quantity', '')::numeric, 0),
        NULLIF(v_plan->>'paddy_batch_id', '')::uuid,
        COALESCE(NULLIF(v_plan->>'source', ''), 'Storage move')
      );
    END LOOP;
  END IF;
  RETURN public.move_stock_between_storage(p_source_id, p_destination_id, p_lots, p_remarks, p_adjustments);
END;
$function$;

REVOKE ALL ON FUNCTION public.move_stock_with_godown_plans(uuid, uuid, jsonb, text, jsonb, jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.move_stock_with_godown_plans(uuid, uuid, jsonb, text, jsonb, jsonb) TO authenticated, service_role;-- Storing a Mill Batch together with the godown details it needs: all saved, or none.
CREATE OR REPLACE FUNCTION public.complete_mill_batch_with_godown_plans(
  p_mill_transfer_id uuid, p_destinations jsonb, p_godown_plans jsonb DEFAULT NULL::jsonb)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_plan jsonb;
BEGIN
  IF NOT public.is_staff(auth.uid()) THEN
    RAISE EXCEPTION 'Only mill staff can do this';
  END IF;
  -- The plan is saved first because the grain lands in this same step and reads it.
  IF p_godown_plans IS NOT NULL AND jsonb_typeof(p_godown_plans) = 'array' THEN
    FOR v_plan IN SELECT value FROM jsonb_array_elements(p_godown_plans) LOOP
      PERFORM public.plan_godown_arrival(
        (v_plan->>'godown_id')::uuid,
        v_plan->>'lot_number',
        COALESCE(NULLIF(v_plan->>'product', ''), 'rice')::public.product_type,
        v_plan->>'variety',
        COALESCE(NULLIF(v_plan->>'quantity', '')::numeric, 0),
        NULLIF(v_plan->>'paddy_batch_id', '')::uuid,
        COALESCE(NULLIF(v_plan->>'source', ''), 'Mill')
      );
    END LOOP;
  END IF;
  RETURN public.complete_mill_batch(p_mill_transfer_id, p_destinations);
END;
$function$;

REVOKE ALL ON FUNCTION public.complete_mill_batch_with_godown_plans(uuid, jsonb, jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.complete_mill_batch_with_godown_plans(uuid, jsonb, jsonb) TO authenticated, service_role;

-- ===== 51_mill_settings_owner_can_create.sql =====
GRANT INSERT ON public.mill_settings TO authenticated;

DROP POLICY IF EXISTS ms_insert_owner ON public.mill_settings;
CREATE POLICY ms_insert_owner ON public.mill_settings
  FOR INSERT TO authenticated
  WITH CHECK (public.is_owner((SELECT auth.uid())));
-- Sign-in accounts are not kept in the database's own account list in this project;
-- the batch timeline reads the person's email from their profile instead.
DO $$
DECLARE def text;
BEGIN
  SELECT pg_get_functiondef(p.oid) INTO def FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public' AND p.proname = 'record_input_batch_event';
  EXECUTE replace(def, 'FROM auth.users', 'FROM public.profiles');
END $$;
CREATE OR REPLACE FUNCTION public.join_distinct_labels(p_values text[])
RETURNS text
LANGUAGE sql
IMMUTABLE
SET search_path TO 'public'
AS $fn$
  SELECT string_agg(label, ', ' ORDER BY label)
  FROM (
    SELECT DISTINCT trim(part) AS label
    FROM unnest(COALESCE(p_values, ARRAY[]::text[])) AS value,
         LATERAL regexp_split_to_table(COALESCE(value, ''), ',') AS part
    WHERE trim(part) <> ''
  ) AS labels;
$fn$;
GRANT EXECUTE ON FUNCTION public.join_distinct_labels(text[]) TO authenticated, service_role;

CREATE OR REPLACE FUNCTION public.dryer_holding_metadata(p_dryer_id uuid, p_include_holding_id uuid DEFAULT NULL::uuid)
 RETURNS TABLE(process text, variety text)
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  SELECT public.join_distinct_labels(array_agg(pb.process)),
         public.join_distinct_labels(array_agg(pb.variety))
  FROM public.dryer_holding_entries AS holding
  JOIN public.plant_batches AS pb ON pb.id = holding.plant_batch_id
  WHERE holding.dryer_id = p_dryer_id
    AND holding.status = 'open'
    AND (holding.transferred_at IS NOT NULL OR holding.id = p_include_holding_id);
$function$;

CREATE OR REPLACE FUNCTION public.start_dryer_load(p_dryer_id uuid, p_target_duration_seconds integer DEFAULT NULL::integer)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_run_id uuid;
  v_event_at timestamptz := now();
  v_holding_ids uuid[];
  v_holding_quantity numeric := 0;
  v_batch public.dried_plant_batches;
  v_batch_id uuid;
  v_batch_number integer;
  v_run_number integer;
  v_plant_batch_id uuid;
  v_process text;
  v_variety text;
BEGIN
  SELECT run.id INTO v_run_id
  FROM public.dryer_runs AS run
  WHERE run.dryer_id = p_dryer_id AND run.ended_at IS NULL
  ORDER BY run.started_at DESC
  LIMIT 1
  FOR UPDATE;
  IF v_run_id IS NOT NULL THEN
    RETURN v_run_id;
  END IF;

  PERFORM 1 FROM public.storage_places WHERE id = p_dryer_id AND type = 'dryer' FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Dryer not found';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.active_unload_batches AS unload
    WHERE unload.dryer_id = p_dryer_id AND unload.status = 'transfer_pending'
  ) THEN
    RAISE EXCEPTION 'Complete the pending unload from this Dryer before starting it';
  END IF;

  PERFORM 1
  FROM public.dryer_holding_entries AS holding
  WHERE holding.dryer_id = p_dryer_id AND holding.status = 'open'
  FOR UPDATE;

  SELECT array_agg(holding.id ORDER BY holding.transferred_at, holding.entered_at, holding.id),
         COALESCE(SUM(holding.quantity), 0)
  INTO v_holding_ids, v_holding_quantity
  FROM public.dryer_holding_entries AS holding
  WHERE holding.dryer_id = p_dryer_id
    AND holding.status = 'open'
    AND holding.transferred_at IS NOT NULL;

  -- What is already in the dryer from an earlier run and not yet unloaded.
  SELECT batch.* INTO v_batch
  FROM public.dried_plant_batches AS batch
  WHERE batch.dryer_id = p_dryer_id
    AND COALESCE(batch.remaining_quantity, batch.total_quantity - COALESCE(batch.unloaded_quantity, 0)) > 0
  ORDER BY batch.started_at DESC, batch.created_at DESC
  LIMIT 1
  FOR UPDATE;
  v_batch_id := v_batch.id;

  IF v_batch_id IS NULL AND COALESCE(v_holding_quantity, 0) <= 0 THEN
    IF EXISTS (
      SELECT 1 FROM public.dryer_holding_entries AS holding
      WHERE holding.dryer_id = p_dryer_id AND holding.status = 'open'
    ) THEN
      RAISE EXCEPTION 'Complete the transfer to this Dryer before starting it';
    END IF;
    RAISE EXCEPTION 'This Dryer is empty. Issue paddy to it and complete the transfer first';
  END IF;

  -- Close the holdings first so the dryer quantity is not counted twice.
  IF COALESCE(v_holding_quantity, 0) > 0 THEN
    UPDATE public.dryer_holding_entries
    SET status = 'closed', closed_at = v_event_at
    WHERE id = ANY(v_holding_ids);
  END IF;

  IF v_batch_id IS NULL THEN
    v_batch_number := nextval('public.dried_plant_batch_seq');
    INSERT INTO public.dried_plant_batches(
      dryer_id, batch_number, total_quantity, unloaded_quantity, status,
      started_at, lifecycle_version
    ) VALUES (
      p_dryer_id, v_batch_number, v_holding_quantity, 0, 'active', v_event_at, 'clean_v1'
    )
    RETURNING id INTO v_batch_id;
  ELSE
    v_batch_number := v_batch.batch_number;
    IF COALESCE(v_holding_quantity, 0) > 0 THEN
      UPDATE public.dried_plant_batches
      SET total_quantity = total_quantity + v_holding_quantity,
          status = 'active', completed_at = NULL, updated_at = v_event_at
      WHERE id = v_batch_id;
    END IF;
  END IF;

  v_run_id := gen_random_uuid();

  -- The run is filed under the first plant batch that went into this dried batch.
  SELECT source.plant_batch_id INTO v_plant_batch_id
  FROM public.dried_plant_batch_sources AS source
  WHERE source.dried_plant_batch_id = v_batch_id AND source.plant_batch_id IS NOT NULL
  ORDER BY source.created_at, source.id
  LIMIT 1;
  IF v_plant_batch_id IS NULL THEN
    SELECT holding.plant_batch_id INTO v_plant_batch_id
    FROM public.dryer_holding_entries AS holding
    WHERE holding.id = ANY(COALESCE(v_holding_ids, ARRAY[]::uuid[]))
    ORDER BY holding.transferred_at, holding.entered_at, holding.id
    LIMIT 1;
  END IF;

  SELECT COALESCE(MAX(run.run_number), 0) + 1 INTO v_run_number
  FROM public.dryer_runs AS run
  WHERE run.dried_plant_batch_id = v_batch_id;

  INSERT INTO public.dryer_runs(
    id, dryer_id, plant_batch_id, dried_plant_batch_id, started_at, run_number, batch_number,
    target_duration_seconds, lifecycle_version
  ) VALUES (
    v_run_id, p_dryer_id, v_plant_batch_id, v_batch_id, v_event_at, v_run_number, v_batch_number,
    NULLIF(p_target_duration_seconds, 0), 'clean_v1'
  );

  IF COALESCE(v_holding_quantity, 0) > 0 THEN
    INSERT INTO public.dried_plant_batch_sources(
      dried_plant_batch_id, dryer_run_id, plant_batch_id, source_quantity
    )
    SELECT v_batch_id, v_run_id, holding.plant_batch_id, holding.quantity
    FROM public.dryer_holding_entries AS holding
    WHERE holding.id = ANY(v_holding_ids);
  END IF;

  SELECT public.join_distinct_labels(array_agg(pb.process)),
         public.join_distinct_labels(array_agg(pb.variety))
  INTO v_process, v_variety
  FROM public.dried_plant_batch_sources AS source
  JOIN public.plant_batches AS pb ON pb.id = source.plant_batch_id
  WHERE source.dried_plant_batch_id = v_batch_id;

  UPDATE public.dried_plant_batches
  SET dryer_run_id = COALESCE(dryer_run_id, v_run_id),
      source_load_id = COALESCE(source_load_id, v_run_id),
      process = COALESCE(v_process, process),
      variety = COALESCE(v_variety, variety),
      updated_at = v_event_at
  WHERE id = v_batch_id;

  UPDATE public.analysis_records AS analysis
  SET processing_load_id = v_run_id
  WHERE analysis.plant_batch_id IN (
      SELECT holding.plant_batch_id FROM public.dryer_holding_entries AS holding
      WHERE holding.id = ANY(COALESCE(v_holding_ids, ARRAY[]::uuid[]))
    )
    AND analysis.processing_load_id IS NULL
    AND analysis.analysis_scope <> 'combined';

  PERFORM public.reconcile_dryer_storage_quantity(p_dryer_id);

  UPDATE public.storage_places
  SET activity_status = 'drying',
      dryer_operating_status = 'running',
      drying_status = 'holding',
      drying_started_at = v_event_at,
      drying_completed_at = NULL,
      loading_process = COALESCE(v_process, loading_process),
      loading_variety = COALESCE(v_variety, loading_variety)
  WHERE id = p_dryer_id;

  INSERT INTO public.storage_activity_events(
    physical_place_id, event_type, workflow_type, workflow_id, quantity, unit,
    destination_place_id, event_at, metadata, created_by, plant_batch_id, processing_load_id, output_batch_id
  )
  SELECT p_dryer_id, 'drying_started', 'drying', v_run_id, place.quantity, 'ton',
    p_dryer_id, v_event_at,
    jsonb_build_object('process', v_process, 'variety', v_variety,
      'dried_plant_batch_id', v_batch_id, 'batch_number', v_batch_number, 'run_number', v_run_number),
    auth.uid(), v_plant_batch_id, v_run_id, v_batch_id
  FROM public.storage_places AS place WHERE place.id = p_dryer_id;

  RETURN v_run_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.sync_plant_batch_metadata()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_process text;
  v_variety text;
BEGIN
  SELECT public.join_distinct_labels(array_agg(src.process)), public.join_distinct_labels(array_agg(src.variety))
  INTO v_process, v_variety
  FROM (
    SELECT
      COALESCE(meta.process, NULLIF(lower(trim(silo.loading_process)), '')) AS process,
      COALESCE(meta.variety, NULLIF(trim(silo.loading_variety), '')) AS variety
    FROM public.plant_batch_source_allocations AS allocation
    LEFT JOIN public.storage_places AS silo ON silo.id = allocation.source_silo_id
    LEFT JOIN LATERAL public.resolve_source_batch_metadata(
      allocation.source_batch_id, allocation.source_issue_id
    ) AS meta ON true
    WHERE allocation.plant_batch_id = NEW.plant_batch_id
  ) AS src;

  UPDATE public.plant_batches
  SET process = COALESCE(v_process, process),
      variety = COALESCE(v_variety, variety),
      updated_at = now()
  WHERE id = NEW.plant_batch_id;
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.start_cooking_load(p_cooker_id uuid, p_process_done text DEFAULT 'steam'::text, p_target_duration_seconds integer DEFAULT NULL::integer)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_operation public.cooker_operations;
  v_operation_id uuid;
  v_event_at timestamptz := now();
  v_holding_ids uuid[];
  v_holding_quantity numeric := 0;
  v_first_plant_batch uuid;
  v_first_silo uuid;
  v_process text;
  v_variety text;
  v_batch_number integer;
  v_run_number integer;
BEGIN
  -- Cookers only steam; boilers only boil.
  SELECT CASE WHEN type = 'boiler' THEN 'boiled' ELSE 'steam' END
  INTO p_process_done
  FROM public.storage_places
  WHERE id = p_cooker_id;
  IF p_process_done NOT IN ('steam', 'boiled') THEN
    RAISE EXCEPTION 'Cooker Process Done must be steam or boiled';
  END IF;

  SELECT operation.id INTO v_operation_id
  FROM public.cooker_operations AS operation
  WHERE operation.cooker_id = p_cooker_id
    AND operation.status = 'cooking'
  ORDER BY operation.cooking_started_at DESC
  LIMIT 1
  FOR UPDATE;
  IF v_operation_id IS NOT NULL THEN
    RETURN v_operation_id;
  END IF;

  PERFORM 1 FROM public.storage_places WHERE id = p_cooker_id AND type IN ('cooker', 'boiler') FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Cooker not found';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.cooker_unload_batches AS unload
    WHERE unload.cooker_id = p_cooker_id AND unload.status = 'transfer_pending'
  ) THEN
    RAISE EXCEPTION 'Complete the pending unload from this Cooker before starting it';
  END IF;

  PERFORM 1
  FROM public.cooker_holding_entries AS holding
  WHERE holding.cooker_id = p_cooker_id AND holding.status = 'open'
  FOR UPDATE;

  SELECT array_agg(holding.id ORDER BY holding.transferred_at, holding.entered_at, holding.id),
         COALESCE(SUM(holding.quantity), 0)
  INTO v_holding_ids, v_holding_quantity
  FROM public.cooker_holding_entries AS holding
  WHERE holding.cooker_id = p_cooker_id
    AND holding.status = 'open'
    AND holding.transferred_at IS NOT NULL;

  -- A load that was cooked before, switched off, and is still in the cooker.
  SELECT operation.* INTO v_operation
  FROM public.cooker_operations AS operation
  WHERE operation.cooker_id = p_cooker_id
    AND operation.status IN ('issued', 'completed')
    AND operation.transfer_completed_at IS NOT NULL
    AND COALESCE((
      SELECT cooked.remaining_quantity FROM public.cooked_plant_batches AS cooked
      WHERE cooked.cooker_operation_id = operation.id
      ORDER BY cooked.created_at DESC LIMIT 1
    ), operation.quantity) > 0
  ORDER BY operation.issued_at DESC
  LIMIT 1
  FOR UPDATE;
  v_operation_id := v_operation.id;

  IF v_operation_id IS NULL AND COALESCE(v_holding_quantity, 0) <= 0 THEN
    IF EXISTS (
      SELECT 1 FROM public.cooker_holding_entries AS holding
      WHERE holding.cooker_id = p_cooker_id AND holding.status = 'open'
    ) THEN
      RAISE EXCEPTION 'Complete the transfer to this Cooker before starting it';
    END IF;
    RAISE EXCEPTION 'This Cooker is empty. Issue paddy to it and complete the transfer first';
  END IF;

  IF COALESCE(v_holding_quantity, 0) > 0 THEN
    UPDATE public.cooker_holding_entries
    SET status = 'closed', closed_at = v_event_at
    WHERE id = ANY(v_holding_ids);

    SELECT holding.plant_batch_id INTO v_first_plant_batch
    FROM public.cooker_holding_entries AS holding
    WHERE holding.id = ANY(v_holding_ids)
    ORDER BY holding.transferred_at, holding.entered_at, holding.id
    LIMIT 1;

    SELECT allocation.source_silo_id INTO v_first_silo
    FROM public.plant_batch_source_allocations AS allocation
    WHERE allocation.plant_batch_id = v_first_plant_batch
    ORDER BY allocation.created_at, allocation.id
    LIMIT 1;

    SELECT public.join_distinct_labels(array_agg(pb.process)),
           public.join_distinct_labels(array_agg(pb.variety))
    INTO v_process, v_variety
    FROM public.cooker_holding_entries AS holding
    JOIN public.plant_batches AS pb ON pb.id = holding.plant_batch_id
    WHERE holding.id = ANY(v_holding_ids);
  END IF;

  IF v_operation_id IS NULL THEN
    v_operation_id := gen_random_uuid();
    v_batch_number := nextval('public.cooker_plant_batch_seq');
    INSERT INTO public.cooker_operations(
      id, cooker_id, source_paddy_silo_id, plant_batch_id, quantity, process, process_done,
      source_process, source_variety, status, issued_at, transfer_completed_at, cooking_started_at,
      batch_number, target_duration_seconds, lifecycle_version
    ) VALUES (
      v_operation_id, p_cooker_id, v_first_silo, v_first_plant_batch, v_holding_quantity,
      COALESCE(v_process, 'raw rice'), p_process_done,
      COALESCE(v_process, 'raw rice'), COALESCE(v_variety, 'Mixed'), 'cooking', v_event_at, v_event_at, v_event_at,
      v_batch_number, NULLIF(p_target_duration_seconds, 0), 'clean_v1'
    );
    INSERT INTO public.cooker_plant_batches(
      cooker_operation_id, batch_number, total_quantity, remaining_quantity,
      process, process_done, variety, status
    ) VALUES (
      v_operation_id, v_batch_number, v_holding_quantity, v_holding_quantity,
      COALESCE(v_process, 'raw rice'), p_process_done, COALESCE(v_variety, 'Mixed'), 'cooking'
    );
  ELSE
    UPDATE public.cooker_operations
    SET quantity = quantity + COALESCE(v_holding_quantity, 0),
        status = 'cooking',
        process_done = p_process_done,
        cooking_started_at = COALESCE(cooking_started_at, v_event_at),
        cooking_completed_at = NULL,
        target_duration_seconds = NULLIF(p_target_duration_seconds, 0),
        updated_at = v_event_at
    WHERE id = v_operation_id;
    UPDATE public.cooker_plant_batches
    SET total_quantity = total_quantity + COALESCE(v_holding_quantity, 0),
        remaining_quantity = remaining_quantity + COALESCE(v_holding_quantity, 0),
        process_done = p_process_done,
        status = 'cooking',
        updated_at = v_event_at
    WHERE cooker_operation_id = v_operation_id;
    UPDATE public.cooked_plant_batches
    SET total_quantity = total_quantity + COALESCE(v_holding_quantity, 0),
        remaining_quantity = remaining_quantity + COALESCE(v_holding_quantity, 0),
        process_done = p_process_done,
        updated_at = v_event_at
    WHERE cooker_operation_id = v_operation_id AND status = 'active';
  END IF;

  IF COALESCE(v_holding_quantity, 0) > 0 THEN
    INSERT INTO public.cooker_operation_sources(
      cooker_operation_id, source_paddy_silo_id, plant_batch_id, quantity
    )
    SELECT v_operation_id,
      (SELECT allocation.source_silo_id FROM public.plant_batch_source_allocations AS allocation
       WHERE allocation.plant_batch_id = holding.plant_batch_id
       ORDER BY allocation.created_at, allocation.id LIMIT 1),
      holding.plant_batch_id, holding.quantity
    FROM public.cooker_holding_entries AS holding
    WHERE holding.id = ANY(v_holding_ids);

    INSERT INTO public.cooked_plant_batch_sources(
      cooked_plant_batch_id, source_paddy_silo_id, plant_batch_id, quantity
    )
    SELECT cooked.id,
      (SELECT allocation.source_silo_id FROM public.plant_batch_source_allocations AS allocation
       WHERE allocation.plant_batch_id = holding.plant_batch_id
       ORDER BY allocation.created_at, allocation.id LIMIT 1),
      holding.plant_batch_id, holding.quantity
    FROM public.cooker_holding_entries AS holding
    JOIN public.cooked_plant_batches AS cooked
      ON cooked.cooker_operation_id = v_operation_id AND cooked.status = 'active'
    WHERE holding.id = ANY(v_holding_ids)
    ON CONFLICT DO NOTHING;

    UPDATE public.analysis_records AS analysis
    SET processing_load_id = v_operation_id
    WHERE analysis.plant_batch_id IN (
        SELECT holding.plant_batch_id FROM public.cooker_holding_entries AS holding
        WHERE holding.id = ANY(v_holding_ids)
      )
      AND analysis.processing_load_id IS NULL
      AND analysis.analysis_scope <> 'combined';
  END IF;

  SELECT COALESCE(MAX(run.run_number), 0) + 1 INTO v_run_number
  FROM public.cooker_runs AS run
  WHERE run.cooker_operation_id = v_operation_id;

  INSERT INTO public.cooker_runs(
    cooker_operation_id, run_number, started_at, process_done, target_duration_seconds
  ) VALUES (
    v_operation_id, v_run_number, v_event_at, p_process_done, NULLIF(p_target_duration_seconds, 0)
  );

  UPDATE public.storage_places
  SET activity_status = 'cooking',
      loading_process = COALESCE(v_process, loading_process),
      loading_variety = COALESCE(v_variety, loading_variety)
  WHERE id = p_cooker_id;

  INSERT INTO public.storage_activity_events(
    physical_place_id, event_type, workflow_type, workflow_id, quantity, unit,
    destination_place_id, event_at, metadata, created_by, processing_load_id
  )
  SELECT p_cooker_id, 'cooking_started', 'cooking', v_operation_id, operation.quantity, 'ton',
    p_cooker_id, v_event_at,
    jsonb_build_object('process', operation.process, 'variety', operation.source_variety,
      'process_done', p_process_done, 'run_number', v_run_number),
    auth.uid(), v_operation_id
  FROM public.cooker_operations AS operation WHERE operation.id = v_operation_id;

  RETURN v_operation_id;
END;
$function$;
-- 1. A started cooker or boiler unload can be cancelled, like a dryer unload: nothing has
--    moved yet, so the destinations stop reading "Loading", the machine stops reading
--    "Unloading" and the load is ready to unload again.
CREATE OR REPLACE FUNCTION public.cancel_cooker_unload(p_cooker_operation_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_operation public.cooker_operations;
  v_unload public.cooker_unload_batches;
  v_dest record;
  v_was_cooked boolean;
BEGIN
  IF NOT public.is_staff(auth.uid()) THEN
    RAISE EXCEPTION 'Only mill staff can cancel a cooker unload';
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
  ORDER BY started_at DESC
  LIMIT 1
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Cooker unload batch not found';
  END IF;

  FOR v_dest IN
    SELECT target_silo_id, quantity
    FROM public.cooker_unload_destinations
    WHERE cooker_unload_batch_id = v_unload.id
  LOOP
    UPDATE public.storage_places
    SET loading_qty_qtl = GREATEST(0, COALESCE(loading_qty_qtl, 0) - v_dest.quantity),
        activity_status = CASE
          -- Another load still on its way in keeps the place "Loading".
          WHEN COALESCE(loading_qty_qtl, 0) - v_dest.quantity > 0.0001 THEN activity_status
          WHEN COALESCE(unloading_qty, 0) > 0.0001 THEN 'unloading'
          WHEN type = 'dryer' AND dryer_operating_status = 'running' THEN activity_status
          ELSE 'holding' END,
        -- An empty place that was only waiting for this load names no grain afterwards.
        loading_process = CASE
          WHEN COALESCE(quantity, 0) <= 0.0001 AND COALESCE(loading_qty_qtl, 0) - v_dest.quantity <= 0.0001
            THEN NULL ELSE loading_process END,
        loading_variety = CASE
          WHEN COALESCE(quantity, 0) <= 0.0001 AND COALESCE(loading_qty_qtl, 0) - v_dest.quantity <= 0.0001
            THEN NULL ELSE loading_variety END
    WHERE id = v_dest.target_silo_id;

    -- The godown details saved for this unload go with it.
    DELETE FROM public.godown_arrival_plans
    WHERE id = (
      SELECT plan.id
      FROM public.godown_arrival_plans AS plan
      WHERE plan.godown_id = v_dest.target_silo_id
        AND plan.source IN ('Cooker unload', 'Boiler unload')
        AND abs(plan.quantity - v_dest.quantity) < 0.0005
      ORDER BY plan.created_at DESC
      LIMIT 1
    );
    PERFORM public.release_storage_location_lock(v_dest.target_silo_id, 'cooker_unload', v_unload.id::text);
  END LOOP;
  PERFORM public.release_storage_location_lock(v_unload.cooker_id, 'cooker_unload', v_unload.id::text);

  -- Deductions and additions typed for this unload were never applied.
  DELETE FROM public.transfer_adjustments
  WHERE workflow_type = 'cooker_unload' AND workflow_id = v_unload.id AND status = 'draft';

  -- The "started" entries of this unload leave the movement record with it.
  DELETE FROM public.storage_activity_events
  WHERE workflow_type = 'cooker_unload'
    AND workflow_id::text = p_cooker_operation_id::text
    AND event_type IN ('loading_started', 'unloading_started')
    AND event_at = v_unload.started_at;

  UPDATE public.storage_places
  SET unloading_qty = GREATEST(0, COALESCE(unloading_qty, 0) - v_unload.unload_quantity),
      activity_status = CASE
        WHEN COALESCE(unloading_qty, 0) - v_unload.unload_quantity > 0.0001 THEN 'unloading'
        WHEN COALESCE(loading_qty_qtl, 0) > 0.0001 THEN 'loading'
        ELSE 'holding' END
  WHERE id = v_operation.cooker_id;

  -- Starting the unload ended any cooking; a load that was never run goes back to "issued".
  v_was_cooked := EXISTS (
      SELECT 1 FROM public.cooker_runs WHERE cooker_operation_id = p_cooker_operation_id)
    OR v_operation.cooking_completed_at IS DISTINCT FROM v_operation.unload_started_at;
  UPDATE public.cooker_operations
  SET status = CASE WHEN v_was_cooked THEN 'completed' ELSE 'issued' END,
      cooking_completed_at = CASE WHEN v_was_cooked THEN cooking_completed_at ELSE NULL END,
      unload_started_at = NULL,
      updated_at = now()
  WHERE id = p_cooker_operation_id;

  DELETE FROM public.cooker_unload_destinations WHERE cooker_unload_batch_id = v_unload.id;
  DELETE FROM public.cooker_unload_batches WHERE id = v_unload.id;
  RETURN true;
END;
$function$;

REVOKE ALL ON FUNCTION public.cancel_cooker_unload(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.cancel_cooker_unload(uuid) TO authenticated, service_role;

-- 2. "Don't warn again" is remembered against the single input batch, not the whole paddy
--    lot: a batch's lineage names the input batch it was issued as, and the lot only when
--    no input batch is known.
CREATE OR REPLACE FUNCTION public.batch_lineage_ids(p_batch_id uuid, p_depth integer DEFAULT 0)
 RETURNS uuid[]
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
  IF p_batch_id IS NULL OR p_depth > 8 THEN
    RETURN v_ids;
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

  FOREACH v_source IN ARRAY v_sources
  LOOP
    CONTINUE WHEN v_source IS NULL OR v_source = ANY (v_ids);
    v_ids := v_ids || public.batch_lineage_ids(v_source, p_depth + 1);
  END LOOP;

  RETURN ARRAY(SELECT DISTINCT x FROM unnest(v_ids) AS x WHERE x IS NOT NULL);
END;
$function$;
-- Each run is rounded to whole seconds before the runs are added up, exactly as batch_history
-- lists them, so a total and the runs it comes from can no longer differ by a second.
CREATE OR REPLACE FUNCTION public.batch_process_seconds(p_batch_id uuid, p_depth integer DEFAULT 0)
 RETURNS TABLE(dry_seconds bigint, boil_seconds bigint, steam_seconds bigint)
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
  IF p_batch_id IS NULL OR p_depth > 8 THEN
    RETURN QUERY SELECT 0::bigint, 0::bigint, 0::bigint;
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

  FOREACH v_source IN ARRAY v_sources
  LOOP
    CONTINUE WHEN v_source IS NULL OR v_source = p_batch_id;
    SELECT t.dry_seconds, t.boil_seconds, t.steam_seconds INTO v_child
    FROM public.batch_process_seconds(v_source, p_depth + 1) AS t;
    -- Sources that were merged ran side by side, so the longest one counts.
    v_child_dry := GREATEST(v_child_dry, COALESCE(v_child.dry_seconds, 0));
    v_child_boil := GREATEST(v_child_boil, COALESCE(v_child.boil_seconds, 0));
    v_child_steam := GREATEST(v_child_steam, COALESCE(v_child.steam_seconds, 0));
  END LOOP;

  RETURN QUERY SELECT v_dry + v_child_dry, v_boil + v_child_boil, v_steam + v_child_steam;
END;
$function$;

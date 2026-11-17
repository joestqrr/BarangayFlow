--
-- PostgreSQL database dump
--

\restrict cfiLCgcasgTV4cfwKdhq0wpbODFi3gaUdpDHi87UbjEseLmW7bu19tW8CPDXW9F

-- Dumped from database version 18.6
-- Dumped by pg_dump version 18.6

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET transaction_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Name: prevent_activity_log_mutation(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.prevent_activity_log_mutation() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
        BEGIN
            RAISE EXCEPTION 'activity_log is append-only';
        END;
        $$;


SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: activity_log; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.activity_log (
    id integer NOT NULL,
    event_type character varying(40) NOT NULL,
    username_typed character varying(255),
    user_id integer,
    ip_address character varying(64),
    user_agent character varying(500),
    details text,
    created_at timestamp with time zone NOT NULL
);


--
-- Name: activity_log_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.activity_log_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: activity_log_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.activity_log_id_seq OWNED BY public.activity_log.id;


--
-- Name: alembic_version; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.alembic_version (
    version_num character varying(32) NOT NULL
);


--
-- Name: audit_logs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.audit_logs (
    id integer NOT NULL,
    actor_user_id integer,
    action character varying(100) NOT NULL,
    request_id integer,
    details text,
    created_at timestamp with time zone NOT NULL,
    barangay_id integer
);


--
-- Name: audit_logs_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.audit_logs_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: audit_logs_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.audit_logs_id_seq OWNED BY public.audit_logs.id;


--
-- Name: auth_questions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.auth_questions (
    id integer NOT NULL,
    user_id integer NOT NULL,
    question_key integer NOT NULL,
    question_text character varying(255) NOT NULL,
    answer_hash character varying(255) NOT NULL,
    created_at timestamp with time zone NOT NULL
);


--
-- Name: auth_questions_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.auth_questions_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: auth_questions_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.auth_questions_id_seq OWNED BY public.auth_questions.id;


--
-- Name: barangays; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.barangays (
    id integer NOT NULL,
    name character varying(150) NOT NULL,
    slug character varying(80) NOT NULL,
    psgc_code character varying(12),
    city_municipality character varying(120) NOT NULL,
    province character varying(120) NOT NULL,
    region character varying(120),
    address text,
    public_contact character varying(255),
    logo_url character varying(500),
    office_hours text,
    is_active boolean NOT NULL,
    accepting_registrations boolean NOT NULL,
    reference_prefix character varying(12) NOT NULL,
    verification_policy json,
    workflow_config json,
    created_at timestamp with time zone NOT NULL,
    updated_at timestamp with time zone NOT NULL
);


--
-- Name: barangays_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.barangays_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: barangays_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.barangays_id_seq OWNED BY public.barangays.id;


--
-- Name: document_requests; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.document_requests (
    id integer NOT NULL,
    reference_number character varying(32) NOT NULL,
    resident_user_id integer NOT NULL,
    document_type_id integer NOT NULL,
    purpose text NOT NULL,
    request_type character varying(100),
    status character varying(50) NOT NULL,
    staff_remarks text,
    pickup_instructions text,
    created_at timestamp with time zone NOT NULL,
    updated_at timestamp with time zone NOT NULL,
    client_token character varying(64),
    barangay_id integer NOT NULL,
    document_type_version_id integer NOT NULL,
    form_data json,
    terms_snapshot json NOT NULL,
    document_type_name_snapshot character varying(150),
    requirements_complete boolean DEFAULT false NOT NULL,
    verification_policy_version integer
);


--
-- Name: document_requests_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.document_requests_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: document_requests_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.document_requests_id_seq OWNED BY public.document_requests.id;


--
-- Name: document_requirements; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.document_requirements (
    id integer NOT NULL,
    document_type_id integer NOT NULL,
    label character varying(255) NOT NULL,
    detail character varying(255),
    is_required boolean NOT NULL,
    sort_order integer NOT NULL
);


--
-- Name: document_requirements_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.document_requirements_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: document_requirements_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.document_requirements_id_seq OWNED BY public.document_requirements.id;


--
-- Name: document_type_versions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.document_type_versions (
    id integer NOT NULL,
    document_type_id integer NOT NULL,
    version_number integer NOT NULL,
    status character varying(20) NOT NULL,
    name character varying(150) NOT NULL,
    description text,
    fee_note character varying(255),
    processing_time_note character varying(255),
    eligibility_note text,
    pickup_note text,
    instructions text,
    schema json NOT NULL,
    created_by_user_id integer,
    published_by_user_id integer,
    created_at timestamp with time zone NOT NULL,
    published_at timestamp with time zone
);


--
-- Name: document_type_versions_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.document_type_versions_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: document_type_versions_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.document_type_versions_id_seq OWNED BY public.document_type_versions.id;


--
-- Name: document_types; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.document_types (
    id integer NOT NULL,
    name character varying(150) NOT NULL,
    is_active boolean NOT NULL,
    created_at timestamp with time zone NOT NULL,
    updated_at timestamp with time zone NOT NULL,
    barangay_id integer NOT NULL,
    published_version_id integer
);


--
-- Name: document_types_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.document_types_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: document_types_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.document_types_id_seq OWNED BY public.document_types.id;


--
-- Name: identity_verifications; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.identity_verifications (
    id integer NOT NULL,
    user_id integer NOT NULL,
    barangay_id integer NOT NULL,
    policy_version integer,
    status character varying(30) NOT NULL,
    id_type character varying(80),
    id_front_path character varying(500),
    id_back_path character varying(500),
    selfie_path character varying(500),
    proof_of_residency_path character varying(500),
    id_number_hmac character varying(128),
    id_number_last4 character varying(4),
    extracted_fields json,
    match_score integer,
    match_details json,
    reviewer_user_id integer,
    reviewed_at timestamp with time zone,
    decision_reason text,
    submitted_at timestamp with time zone NOT NULL,
    created_at timestamp with time zone NOT NULL
);


--
-- Name: identity_verifications_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.identity_verifications_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: identity_verifications_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.identity_verifications_id_seq OWNED BY public.identity_verifications.id;


--
-- Name: ip_blocks; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.ip_blocks (
    id integer NOT NULL,
    ip_address character varying(64) NOT NULL,
    failures integer DEFAULT 0 NOT NULL,
    blocked_until timestamp with time zone NOT NULL,
    created_at timestamp with time zone NOT NULL,
    updated_at timestamp with time zone NOT NULL
);


--
-- Name: ip_blocks_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.ip_blocks_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: ip_blocks_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.ip_blocks_id_seq OWNED BY public.ip_blocks.id;


--
-- Name: login_attempts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.login_attempts (
    id integer NOT NULL,
    user_id integer,
    username_typed character varying(255),
    ip_address character varying(64),
    user_agent character varying(500),
    success boolean DEFAULT false NOT NULL,
    reason character varying(40),
    created_at timestamp with time zone NOT NULL
);


--
-- Name: login_attempts_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.login_attempts_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: login_attempts_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.login_attempts_id_seq OWNED BY public.login_attempts.id;


--
-- Name: notifications; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.notifications (
    id integer NOT NULL,
    user_id integer NOT NULL,
    request_id integer,
    title character varying(255) NOT NULL,
    body text NOT NULL,
    is_read boolean NOT NULL,
    created_at timestamp with time zone NOT NULL,
    barangay_id integer NOT NULL
);


--
-- Name: notifications_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.notifications_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: notifications_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.notifications_id_seq OWNED BY public.notifications.id;


--
-- Name: otp_codes; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.otp_codes (
    id integer NOT NULL,
    user_id integer NOT NULL,
    purpose character varying(20) NOT NULL,
    code_hash character varying(255) NOT NULL,
    challenge character varying(64) NOT NULL,
    expires_at timestamp with time zone NOT NULL,
    attempts integer DEFAULT 0 NOT NULL,
    used_at timestamp with time zone,
    created_at timestamp with time zone NOT NULL
);


--
-- Name: otp_codes_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.otp_codes_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: otp_codes_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.otp_codes_id_seq OWNED BY public.otp_codes.id;


--
-- Name: password_history; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.password_history (
    id integer NOT NULL,
    user_id integer NOT NULL,
    password_hash character varying(255) NOT NULL,
    created_at timestamp with time zone NOT NULL
);


--
-- Name: password_history_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.password_history_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: password_history_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.password_history_id_seq OWNED BY public.password_history.id;


--
-- Name: request_attachments; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.request_attachments (
    id integer NOT NULL,
    request_id integer NOT NULL,
    file_name character varying(255) NOT NULL,
    mime_type character varying(100) NOT NULL,
    size_bytes integer NOT NULL,
    storage_path character varying(500) NOT NULL,
    uploaded_by_user_id integer,
    created_at timestamp with time zone NOT NULL,
    requirement_key character varying(80)
);


--
-- Name: request_attachments_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.request_attachments_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: request_attachments_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.request_attachments_id_seq OWNED BY public.request_attachments.id;


--
-- Name: request_status_history; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.request_status_history (
    id integer NOT NULL,
    request_id integer NOT NULL,
    actor_user_id integer,
    prev_status character varying(50),
    new_status character varying(50) NOT NULL,
    remarks text,
    created_at timestamp with time zone NOT NULL
);


--
-- Name: request_status_history_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.request_status_history_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: request_status_history_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.request_status_history_id_seq OWNED BY public.request_status_history.id;


--
-- Name: resident_profiles; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.resident_profiles (
    id integer NOT NULL,
    user_id integer NOT NULL,
    full_name character varying(255) NOT NULL,
    address text NOT NULL,
    contact_number character varying(50),
    created_at timestamp with time zone NOT NULL,
    updated_at timestamp with time zone NOT NULL,
    birthdate date,
    purok character varying(120),
    street character varying(50),
    barangay_name character varying(50),
    municipality character varying(50),
    province character varying(50),
    country character varying(50),
    zip_code character varying(4),
    civil_status character varying(20),
    purok_zone character varying(20),
    years_of_residency integer,
    household_size integer,
    government_id_encrypted text,
    government_id_last4 character varying(4),
    government_id_type character varying(32)
);


--
-- Name: resident_profiles_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.resident_profiles_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: resident_profiles_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.resident_profiles_id_seq OWNED BY public.resident_profiles.id;


--
-- Name: roles; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.roles (
    id integer NOT NULL,
    name character varying(50) NOT NULL,
    description character varying(255)
);


--
-- Name: roles_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.roles_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: roles_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.roles_id_seq OWNED BY public.roles.id;


--
-- Name: security_flags; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.security_flags (
    id integer NOT NULL,
    pattern character varying(40) NOT NULL,
    severity character varying(10) NOT NULL,
    target character varying(255) NOT NULL,
    details text,
    flag_date date NOT NULL,
    created_at timestamp with time zone NOT NULL
);


--
-- Name: security_flags_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.security_flags_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: security_flags_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.security_flags_id_seq OWNED BY public.security_flags.id;


--
-- Name: security_sessions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.security_sessions (
    id character varying(64) NOT NULL,
    user_id integer NOT NULL,
    purpose character varying(20) DEFAULT 'session'::character varying NOT NULL,
    csrf_token character varying(64) NOT NULL,
    ip_address character varying(64),
    user_agent character varying(500),
    created_at timestamp with time zone NOT NULL,
    last_seen_at timestamp with time zone NOT NULL,
    expires_at timestamp with time zone,
    revoked_at timestamp with time zone
);


--
-- Name: users; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.users (
    id integer NOT NULL,
    email character varying(255) NOT NULL,
    password_hash character varying(255) NOT NULL,
    role_id integer NOT NULL,
    is_active boolean NOT NULL,
    created_at timestamp with time zone NOT NULL,
    updated_at timestamp with time zone NOT NULL,
    barangay_id integer,
    permissions json,
    verification_status character varying(30) DEFAULT 'not_required'::character varying NOT NULL,
    consent_version character varying(20),
    consent_at timestamp with time zone,
    username character varying(18),
    id_number character varying(9),
    first_name character varying(22),
    middle_name character varying(22),
    family_name character varying(22),
    name_extension character varying(10),
    email_verified boolean DEFAULT false NOT NULL,
    failed_login_count integer DEFAULT 0 NOT NULL,
    lockout_tier integer DEFAULT 0 NOT NULL,
    locked_until timestamp with time zone,
    last_login_at timestamp with time zone
);


--
-- Name: users_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.users_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: users_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.users_id_seq OWNED BY public.users.id;


--
-- Name: activity_log id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.activity_log ALTER COLUMN id SET DEFAULT nextval('public.activity_log_id_seq'::regclass);


--
-- Name: audit_logs id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.audit_logs ALTER COLUMN id SET DEFAULT nextval('public.audit_logs_id_seq'::regclass);


--
-- Name: auth_questions id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_questions ALTER COLUMN id SET DEFAULT nextval('public.auth_questions_id_seq'::regclass);


--
-- Name: barangays id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.barangays ALTER COLUMN id SET DEFAULT nextval('public.barangays_id_seq'::regclass);


--
-- Name: document_requests id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.document_requests ALTER COLUMN id SET DEFAULT nextval('public.document_requests_id_seq'::regclass);


--
-- Name: document_requirements id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.document_requirements ALTER COLUMN id SET DEFAULT nextval('public.document_requirements_id_seq'::regclass);


--
-- Name: document_type_versions id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.document_type_versions ALTER COLUMN id SET DEFAULT nextval('public.document_type_versions_id_seq'::regclass);


--
-- Name: document_types id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.document_types ALTER COLUMN id SET DEFAULT nextval('public.document_types_id_seq'::regclass);


--
-- Name: identity_verifications id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.identity_verifications ALTER COLUMN id SET DEFAULT nextval('public.identity_verifications_id_seq'::regclass);


--
-- Name: ip_blocks id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ip_blocks ALTER COLUMN id SET DEFAULT nextval('public.ip_blocks_id_seq'::regclass);


--
-- Name: login_attempts id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.login_attempts ALTER COLUMN id SET DEFAULT nextval('public.login_attempts_id_seq'::regclass);


--
-- Name: notifications id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.notifications ALTER COLUMN id SET DEFAULT nextval('public.notifications_id_seq'::regclass);


--
-- Name: otp_codes id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.otp_codes ALTER COLUMN id SET DEFAULT nextval('public.otp_codes_id_seq'::regclass);


--
-- Name: password_history id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.password_history ALTER COLUMN id SET DEFAULT nextval('public.password_history_id_seq'::regclass);


--
-- Name: request_attachments id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.request_attachments ALTER COLUMN id SET DEFAULT nextval('public.request_attachments_id_seq'::regclass);


--
-- Name: request_status_history id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.request_status_history ALTER COLUMN id SET DEFAULT nextval('public.request_status_history_id_seq'::regclass);


--
-- Name: resident_profiles id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.resident_profiles ALTER COLUMN id SET DEFAULT nextval('public.resident_profiles_id_seq'::regclass);


--
-- Name: roles id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.roles ALTER COLUMN id SET DEFAULT nextval('public.roles_id_seq'::regclass);


--
-- Name: security_flags id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.security_flags ALTER COLUMN id SET DEFAULT nextval('public.security_flags_id_seq'::regclass);


--
-- Name: users id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users ALTER COLUMN id SET DEFAULT nextval('public.users_id_seq'::regclass);


--
-- Data for Name: activity_log; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.activity_log (id, event_type, username_typed, user_id, ip_address, user_agent, details, created_at) FROM stdin;
\.


--
-- Data for Name: alembic_version; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.alembic_version (version_num) FROM stdin;
f3a9c2b71d05
\.


--
-- Data for Name: audit_logs; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.audit_logs (id, actor_user_id, action, request_id, details, created_at, barangay_id) FROM stdin;
1	2	request.under_review	1	\N	2026-10-16 15:22:41.539156+08	1
2	2	request.processing	1	\N	2026-10-16 15:22:41.592655+08	1
3	2	request.ready_for_pickup	1	\N	2026-10-16 15:22:41.602168+08	1
4	2	request.completed	1	\N	2026-10-16 15:22:41.614435+08	1
\.


--
-- Data for Name: auth_questions; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.auth_questions (id, user_id, question_key, question_text, answer_hash, created_at) FROM stdin;
1	5	3	Who was your favorite teacher in high school?	scrypt:32768:8:1$K383HzKvyP4dI9lp$0bf9dd8fe68129feb9b31fcb8afb1351e0eb5924f5d9eddb103b8572157b9adaf08c041f4c9af976022bde747dcc79b86c93cc80e881d52da5d3a8d77ebb3b8f	2026-11-17 01:19:09.443463+08
2	5	6	What was the first song you learned by heart?	scrypt:32768:8:1$RiwG7FD4l4beud9t$c65905342b26111b883d6cf8efb1914fabf58bf4ceba40ab480b17022239c97b8483c1830bd7323ff759913ffabaf34de95fd7cbbe7cd303f509d9b2fbd1a0df	2026-11-17 01:19:09.443466+08
3	5	8	What dish did you cook for the first time?	scrypt:32768:8:1$G3ymT50iHGHRbX8L$7b3f26a93947ad91c902c69ec20d907f63a936ea68b97a27e61aa79aab6aec4f55a3387ac68f43fd85800d26dde7292eac0edfb1ea6eeffee9dc91cfc880c21c	2026-11-17 01:19:09.443466+08
4	2	3	Who was your favorite teacher in high school?	scrypt:32768:8:1$i4rDTRYJe10DVmk4$41feb1c9d6f047732b09c178d1d35cdf1495ee8e8b774c0d5d280fc425ff45f35fce6f766b72d190a2397b83bbf2f4c80727913069af339e4868bbedef7338fc	2026-11-17 01:19:09.812929+08
5	2	6	What was the first song you learned by heart?	scrypt:32768:8:1$IV5arwX2U7vHZgnY$838d14e74d96f1fdfb186f37555aee61b7518842a72bc5bb98a3480ff6c4dcf54b923c53bed60c43a18c13d96aa1b6c24253378b44b76a686fd3c3272b6f140e	2026-11-17 01:19:09.812931+08
6	2	8	What dish did you cook for the first time?	scrypt:32768:8:1$U0HWMl8DmrPKExkz$66e9ffd8c150cbe1d763fe9a93fddea792c42f4be6f90f25af6a5d2e24820b0b55838d96bef0709a063ed691b3b5ffbdb1e00a8527e26aee14015ef100c0a3fb	2026-11-17 01:19:09.812932+08
7	6	3	Who was your favorite teacher in high school?	scrypt:32768:8:1$onYSwEYv7Kk99bUO$d18e9231e119de52965a326dc084e8dcf66000960679b068f4296a0169cf8cacfd01b069f3f1ca68562249111682329cb344ba7422ac5b2d0a820ddaf870eb96	2026-11-17 01:19:10.175045+08
8	6	6	What was the first song you learned by heart?	scrypt:32768:8:1$d2Q6KS8EEkS1kWS8$f010ab49d59f836c6cdd9198b9aac2ecde64b6065399a36ba617bdfc5d8cf6b03bf3c3d655fcc8d6f6e78e540237e7d066767958cc55e6094532ba8d3c0b0c33	2026-11-17 01:19:10.175047+08
9	6	8	What dish did you cook for the first time?	scrypt:32768:8:1$46yWGozplaQvCAp0$02725645870f24df8f9056edfab65f032ce794ee61bd6159943957eb4f87a5f9d22f332796ac7c9c936ed91c43d088b4413916967f6d918131c80d2edbe76587	2026-11-17 01:19:10.175048+08
10	7	3	Who was your favorite teacher in high school?	scrypt:32768:8:1$D837l8sJGhQukwzM$f4377e2960094b34b0138dcaa99d0d7b6c2dfe4e49d800028f495403049ad6d9e11a79b678137db09ee3ef39d220e0b5f548a41eadf17ca5acd0dd22368cbbdc	2026-11-17 01:19:10.536734+08
11	7	6	What was the first song you learned by heart?	scrypt:32768:8:1$u3OCZ37u6nEjyRmE$097894818d13b727f80f0919363bc933f6df8ec047280ad54a8fc8cbdc11f34a00bec4ada4e382a269125ff55b9ea5db378be97a034e6d566e3a3b55812fd430	2026-11-17 01:19:10.536737+08
12	7	8	What dish did you cook for the first time?	scrypt:32768:8:1$tWYrUcCNT48spPrl$d00da3e5f23a786492e63ec831784529c2d999c88034d6bcf40d3de7c13f5836946a9b6141f953d2afcdab07cc689301a434555126c3175ecd820d398dc4c68f	2026-11-17 01:19:10.536738+08
13	8	3	Who was your favorite teacher in high school?	scrypt:32768:8:1$OGiVUUjGw1i6gC7w$5e559a18e601e53e8f372ae5954fd6cc546bd6883e82ee55c0d1d0edb877bc0c9042688190689096ef9112c630bb89ff00b01d3371f3090c24c42e539104f792	2026-11-17 01:19:10.82359+08
14	8	6	What was the first song you learned by heart?	scrypt:32768:8:1$4WQNveG3I2eykeFt$4a60543690e39e866edb01fff1434524a30229b663db3f5a0f30819ed23d729633f737fc58adc417492add9bb88dd3934d79f232a4ad751ca39a48e3539d4504	2026-11-17 01:19:10.823593+08
15	8	8	What dish did you cook for the first time?	scrypt:32768:8:1$kCmoCRDh4d0glKli$742f80be629a94ba2520f69546b4c8264cee831ff966b9a1ea1c142c351a70a691c91146d98ab4251e159c8802d478d13e48f66c555430015aaebc7165dcd18d	2026-11-17 01:19:10.823594+08
16	3	3	Who was your favorite teacher in high school?	scrypt:32768:8:1$DY7RBTawi9Ggijge$3f0aad289c883b619035c34902ed543699fbae12e1c2b6d8753bd4a782c0cc8691302d3f069572afb27293901e65803fafe5282910d159a30d21978ba7929911	2026-11-17 01:19:11.216821+08
17	3	6	What was the first song you learned by heart?	scrypt:32768:8:1$HBzNcC9jWZRiuBCo$7444a92b04d2c140ccd8e6d6e6b44d624974f856febe3a2829049b9cb64068f39e52ee333d3e4ba2b3acdd4029f7c8fd9cc2fbb06a23cfc9ee9b130341af12ff	2026-11-17 01:19:11.216826+08
18	3	8	What dish did you cook for the first time?	scrypt:32768:8:1$Oyn6BujoYmeFkpeC$a23ec558d18f7ea09eb9c2c870e9bb7b5e392f6118db564c0a03aa2c8186d3abac722d326168c753c089c86e8eeb944b2e0dc255e963517a9304279c4ee19593	2026-11-17 01:19:11.216827+08
\.


--
-- Data for Name: barangays; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.barangays (id, name, slug, psgc_code, city_municipality, province, region, address, public_contact, logo_url, office_hours, is_active, accepting_registrations, reference_prefix, verification_policy, workflow_config, created_at, updated_at) FROM stdin;
2	Antonio Luna	antonio-luna-cabadbaran	160203002	Cabadbaran City	Agusan del Norte	Caraga (Region XIII)	\N	\N	\N	\N	t	f	BF	\N	\N	2026-11-17 01:19:09.027072+08	2026-11-17 01:19:09.027076+08
3	Bay-ang	bay-ang-cabadbaran	160203005	Cabadbaran City	Agusan del Norte	Caraga (Region XIII)	\N	\N	\N	\N	t	t	BAY	\N	\N	2026-11-17 01:19:09.029309+08	2026-11-17 01:19:09.029312+08
4	Bayabas	bayabas-cabadbaran	160203006	Cabadbaran City	Agusan del Norte	Caraga (Region XIII)	\N	\N	\N	\N	t	f	BF	\N	\N	2026-11-17 01:19:09.030505+08	2026-11-17 01:19:09.030506+08
5	Caasinan	caasinan-cabadbaran	160203007	Cabadbaran City	Agusan del Norte	Caraga (Region XIII)	\N	\N	\N	\N	t	f	BF	\N	\N	2026-11-17 01:19:09.031572+08	2026-11-17 01:19:09.031574+08
6	Cabinet	cabinet-cabadbaran	160203009	Cabadbaran City	Agusan del Norte	Caraga (Region XIII)	\N	\N	\N	\N	t	f	BF	\N	\N	2026-11-17 01:19:09.032674+08	2026-11-17 01:19:09.032675+08
7	Calamba	calamba-cabadbaran	160203010	Cabadbaran City	Agusan del Norte	Caraga (Region XIII)	\N	\N	\N	\N	t	f	BF	\N	\N	2026-11-17 01:19:09.033665+08	2026-11-17 01:19:09.033667+08
8	Calibunan	calibunan-cabadbaran	160203011	Cabadbaran City	Agusan del Norte	Caraga (Region XIII)	\N	\N	\N	\N	t	f	BF	\N	\N	2026-11-17 01:19:09.034905+08	2026-11-17 01:19:09.034907+08
9	Comagascas	comagascas-cabadbaran	160203012	Cabadbaran City	Agusan del Norte	Caraga (Region XIII)	\N	\N	\N	\N	t	f	BF	\N	\N	2026-11-17 01:19:09.035894+08	2026-11-17 01:19:09.035895+08
10	Concepcion	concepcion-cabadbaran	160203013	Cabadbaran City	Agusan del Norte	Caraga (Region XIII)	\N	\N	\N	\N	t	f	BF	\N	\N	2026-11-17 01:19:09.03684+08	2026-11-17 01:19:09.036841+08
11	Del Pilar	del-pilar-cabadbaran	160203014	Cabadbaran City	Agusan del Norte	Caraga (Region XIII)	\N	\N	\N	\N	t	f	BF	\N	\N	2026-11-17 01:19:09.03792+08	2026-11-17 01:19:09.037922+08
12	Katugasan	katugasan-cabadbaran	160203016	Cabadbaran City	Agusan del Norte	Caraga (Region XIII)	\N	\N	\N	\N	t	f	BF	\N	\N	2026-11-17 01:19:09.038952+08	2026-11-17 01:19:09.038954+08
13	Kauswagan	kauswagan-cabadbaran	160203017	Cabadbaran City	Agusan del Norte	Caraga (Region XIII)	\N	\N	\N	\N	t	f	BF	\N	\N	2026-11-17 01:19:09.039917+08	2026-11-17 01:19:09.039918+08
15	Mabini	mabini-cabadbaran	160203019	Cabadbaran City	Agusan del Norte	Caraga (Region XIII)	\N	\N	\N	\N	t	f	BF	\N	\N	2026-11-17 01:19:09.041636+08	2026-11-17 01:19:09.041637+08
16	Poblacion 1	poblacion-1-cabadbaran	160203021	Cabadbaran City	Agusan del Norte	Caraga (Region XIII)	\N	\N	\N	\N	t	f	BF	\N	\N	2026-11-17 01:19:09.042649+08	2026-11-17 01:19:09.042651+08
17	Poblacion 2	poblacion-2-cabadbaran	160203025	Cabadbaran City	Agusan del Norte	Caraga (Region XIII)	\N	\N	\N	\N	t	f	BF	\N	\N	2026-11-17 01:19:09.043671+08	2026-11-17 01:19:09.043672+08
18	Poblacion 3	poblacion-3-cabadbaran	160203026	Cabadbaran City	Agusan del Norte	Caraga (Region XIII)	\N	\N	\N	\N	t	f	BF	\N	\N	2026-11-17 01:19:09.044688+08	2026-11-17 01:19:09.04469+08
19	Poblacion 4	poblacion-4-cabadbaran	160203027	Cabadbaran City	Agusan del Norte	Caraga (Region XIII)	\N	\N	\N	\N	t	t	POB4	\N	\N	2026-11-17 01:19:09.045759+08	2026-11-17 01:19:09.045761+08
20	Poblacion 5	poblacion-5-cabadbaran	160203028	Cabadbaran City	Agusan del Norte	Caraga (Region XIII)	\N	\N	\N	\N	t	f	BF	\N	\N	2026-11-17 01:19:09.046699+08	2026-11-17 01:19:09.0467+08
21	Poblacion 6	poblacion-6-cabadbaran	160203029	Cabadbaran City	Agusan del Norte	Caraga (Region XIII)	\N	\N	\N	\N	t	f	BF	\N	\N	2026-11-17 01:19:09.047565+08	2026-11-17 01:19:09.047566+08
22	Poblacion 7	poblacion-7-cabadbaran	160203030	Cabadbaran City	Agusan del Norte	Caraga (Region XIII)	\N	\N	\N	\N	t	f	BF	\N	\N	2026-11-17 01:19:09.048435+08	2026-11-17 01:19:09.048436+08
23	Poblacion 8	poblacion-8-cabadbaran	160203031	Cabadbaran City	Agusan del Norte	Caraga (Region XIII)	\N	\N	\N	\N	t	f	BF	\N	\N	2026-11-17 01:19:09.049369+08	2026-11-17 01:19:09.049371+08
24	Poblacion 10	poblacion-10-cabadbaran	160203022	Cabadbaran City	Agusan del Norte	Caraga (Region XIII)	\N	\N	\N	\N	t	f	BF	\N	\N	2026-11-17 01:19:09.050958+08	2026-11-17 01:19:09.05096+08
25	Poblacion 11	poblacion-11-cabadbaran	160203023	Cabadbaran City	Agusan del Norte	Caraga (Region XIII)	\N	\N	\N	\N	t	f	BF	\N	\N	2026-11-17 01:19:09.052277+08	2026-11-17 01:19:09.052278+08
26	Poblacion 12	poblacion-12-cabadbaran	160203024	Cabadbaran City	Agusan del Norte	Caraga (Region XIII)	\N	\N	\N	\N	t	f	BF	\N	\N	2026-11-17 01:19:09.053301+08	2026-11-17 01:19:09.053303+08
27	Puting Bato	puting-bato-cabadbaran	160203033	Cabadbaran City	Agusan del Norte	Caraga (Region XIII)	\N	\N	\N	\N	t	f	BF	\N	\N	2026-11-17 01:19:09.05417+08	2026-11-17 01:19:09.054171+08
28	Sanghan	sanghan-cabadbaran	160203037	Cabadbaran City	Agusan del Norte	Caraga (Region XIII)	\N	\N	\N	\N	t	t	SNGH	\N	\N	2026-11-17 01:19:09.055142+08	2026-11-17 01:19:09.055143+08
29	Soriano	soriano-cabadbaran	160203038	Cabadbaran City	Agusan del Norte	Caraga (Region XIII)	\N	\N	\N	\N	t	f	BF	\N	\N	2026-11-17 01:19:09.056269+08	2026-11-17 01:19:09.056271+08
30	Tolosa	tolosa-cabadbaran	160203040	Cabadbaran City	Agusan del Norte	Caraga (Region XIII)	\N	\N	\N	\N	t	f	BF	\N	\N	2026-11-17 01:19:09.057208+08	2026-11-17 01:19:09.057209+08
31	Mahaba	mahaba-cabadbaran	160203041	Cabadbaran City	Agusan del Norte	Caraga (Region XIII)	\N	\N	\N	\N	t	f	BF	\N	\N	2026-11-17 01:19:09.058259+08	2026-11-17 01:19:09.058261+08
1	Poblacion 9	poblacion-9-cabadbaran	160203032	Cabadbaran City	Agusan del Norte	Caraga (Region XIII)	\N	\N	\N	\N	t	t	POB9	{"mode": "all", "required_document_type_ids": [], "accepted_id_types": ["PhilID", "Driver's License", "Postal ID", "Barangay ID"], "address_match_level": "municipality", "require_id_back": false, "require_selfie": false, "require_proof_of_residency": true, "precheck_enabled": false, "retention_days": 90, "policy_version": 1}	{"status_labels": {"Submitted": "Submitted", "Under Review": "For Review", "Needs Correction": "Needs Correction", "Processing": "Processing", "Ready for Pickup": "Ready for Claim", "Completed": "Completed", "Rejected": "Rejected", "Cancelled": "Cancelled"}, "cancellation_enabled": true, "disabled_transitions": [], "required_remarks": {"Submitted": false, "Under Review": false, "Needs Correction": true, "Processing": false, "Ready for Pickup": false, "Completed": false, "Rejected": true, "Cancelled": false}}	2026-11-17 01:18:59.11731+08	2026-11-17 01:19:11.285715+08
14	La Union	la-union-cabadbaran	160203018	Cabadbaran City	Agusan del Norte	Caraga (Region XIII)	\N	\N	\N	\N	t	t	LAU	{"mode": "none", "required_document_type_ids": [], "accepted_id_types": ["PhilID", "Driver's License", "Postal ID", "Barangay ID"], "address_match_level": "municipality", "require_id_back": false, "require_selfie": false, "require_proof_of_residency": false, "precheck_enabled": false, "retention_days": null, "policy_version": 1}	{"status_labels": {"Submitted": "Submitted", "Under Review": "Under Review", "Needs Correction": "Needs Correction", "Processing": "Processing", "Ready for Pickup": "Ready for Pickup", "Completed": "Completed", "Rejected": "Rejected", "Cancelled": "Cancelled"}, "cancellation_enabled": false, "disabled_transitions": [], "required_remarks": {"Submitted": false, "Under Review": false, "Needs Correction": true, "Processing": true, "Ready for Pickup": false, "Completed": false, "Rejected": true, "Cancelled": false}}	2026-11-17 01:19:09.040782+08	2026-11-17 01:19:11.285717+08
\.


--
-- Data for Name: document_requests; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.document_requests (id, reference_number, resident_user_id, document_type_id, purpose, request_type, status, staff_remarks, pickup_instructions, created_at, updated_at, client_token, barangay_id, document_type_version_id, form_data, terms_snapshot, document_type_name_snapshot, requirements_complete, verification_policy_version) FROM stdin;
1	BF-2026-000001	1	1	Live PG proof	Employment	Completed	\N	Window 3, bring ID.	2026-10-16 15:22:41.445785+08	2026-10-16 15:22:41.615042+08	\N	1	1	\N	{"document_type_id": 1, "document_type_version_id": 1, "version_number": 1, "name": "Barangay Clearance", "description": "Official certification of good standing within the barangay.", "schema_version": 1, "schema": {"version": 1, "fields": [], "attachments": []}, "attachments": [], "requirement_labels": [], "fee_note": "To be confirmed", "fee_amount": null, "processing_time_note": "2-3 business days (to be confirmed with barangay)", "eligibility_note": null, "pickup_note": "Bring original ID at pickup. Wait for Ready for Pickup notice.", "instructions": null, "published_at": "2026-10-16T15:13:31.672630+08:00", "submitted_at": "2026-10-16T15:13:31.672630+08:00"}	Barangay Clearance	t	\N
2	BF-2026-000002	4	1	Phase 6 live proof	\N	Submitted	\N	\N	2026-10-16 15:33:24.840824+08	2026-10-16 15:33:24.852349+08	\N	1	1	\N	{"document_type_id": 1, "document_type_version_id": 1, "version_number": 1, "name": "Barangay Clearance", "description": "Official certification of good standing within the barangay.", "schema_version": 1, "schema": {"version": 1, "fields": [], "attachments": []}, "attachments": [], "requirement_labels": [], "fee_note": "To be confirmed", "fee_amount": null, "processing_time_note": "2-3 business days (to be confirmed with barangay)", "eligibility_note": null, "pickup_note": "Bring original ID at pickup. Wait for Ready for Pickup notice.", "instructions": null, "published_at": "2026-10-16T15:13:31.672630+08:00", "submitted_at": "2026-10-16T15:13:31.672630+08:00"}	Barangay Clearance	t	\N
\.


--
-- Data for Name: document_requirements; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.document_requirements (id, document_type_id, label, detail, is_required, sort_order) FROM stdin;
1	1	Valid government ID	Photo or scanned copy	t	0
2	1	Proof of residency	Utility bill or barangay ID	t	1
3	1	Purpose of request	A short description is enough	t	2
4	2	Valid government ID	Photo or scanned copy	t	0
5	2	Address confirmation	Utility bill or lease	t	1
6	3	Valid government ID	Photo or scanned copy	t	0
7	3	Brief purpose	What the certificate is for	t	1
\.


--
-- Data for Name: document_type_versions; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.document_type_versions (id, document_type_id, version_number, status, name, description, fee_note, processing_time_note, eligibility_note, pickup_note, instructions, schema, created_by_user_id, published_by_user_id, created_at, published_at) FROM stdin;
1	1	1	published	Barangay Clearance	Official certification of good standing within the barangay.	To be confirmed	2-3 business days (to be confirmed with barangay)	\N	Bring original ID at pickup. Wait for Ready for Pickup notice.	\N	{"version": 1, "fields": [], "attachments": []}	\N	\N	2026-10-16 15:13:31.67263+08	2026-10-16 15:13:31.67263+08
2	2	1	published	Certificate of Residency	Certifies residency at the stated address.	To be confirmed	To be confirmed with barangay	\N	Bring original ID at pickup.	\N	{"version": 1, "fields": [], "attachments": []}	\N	\N	2026-10-16 15:13:31.692594+08	2026-10-16 15:13:31.692594+08
3	3	1	published	Certificate of Indigency	Certifies indigency status for assistance applications.	To be confirmed	To be confirmed with barangay	\N	Bring original ID at pickup.	\N	{"version": 1, "fields": [], "attachments": []}	\N	\N	2026-10-16 15:13:31.696749+08	2026-10-16 15:13:31.696749+08
4	3	2	draft	Certificate of Indigency	Certifies indigency status for assistance applications.	Free	2 business days	Low-income residents of Barangay Poblacion 9.	Bring an original ID at pickup.	Attach a valid ID after submitting. Draft: faster processing.	{"version": 1, "fields": [{"key": "purpose", "type": "select", "label": "Purpose of request", "required": true, "options": ["Medical assistance", "Educational assistance", "Other"]}, {"key": "monthly_income", "type": "number", "label": "Monthly household income (PHP)", "required": true}, {"key": "household_size", "type": "number", "label": "Number of people in the household", "required": true}, {"key": "purok", "type": "text", "label": "Purok or sitio", "required": false, "max_length": 120}], "attachments": [{"key": "valid_id", "label": "Valid government ID", "required": true, "max_mb": 5, "accept": ["jpg", "jpeg", "png", "pdf"]}, {"key": "income_certificate", "label": "Barangay income certificate (optional)", "required": false, "max_mb": 5, "accept": ["jpg", "jpeg", "png", "pdf"]}]}	\N	\N	2026-11-17 01:19:11.218263+08	\N
5	4	1	published	Barangay Clearance	Official certification of good standing within Barangay Poblacion 9.	PHP 50.00 (demo; confirm with the barangay)	2-3 business days	Residents of Barangay Poblacion 9 only.	Bring an original ID at pickup. Wait for the Ready for Pickup notice.	Answer every required field, then attach a clear photo of your ID after submitting.	{"version": 1, "fields": [{"key": "purpose", "type": "select", "label": "Purpose of request", "required": true, "options": ["Employment", "Scholarship", "Business permit", "Other"]}, {"key": "complete_address", "type": "textarea", "label": "Complete address in the barangay", "required": true, "max_length": 200}, {"key": "years_of_residency", "type": "number", "label": "Years of residency", "required": true}, {"key": "birthdate", "type": "date", "label": "Birthdate", "required": true}, {"key": "information_is_true", "type": "checkbox", "label": "I certify the information above is true", "required": true}], "attachments": [{"key": "valid_id", "label": "Valid government ID", "required": true, "max_mb": 5, "accept": ["jpg", "jpeg", "png", "pdf"]}, {"key": "proof_of_residency", "label": "Proof of residency", "required": false, "max_mb": 5, "accept": ["jpg", "jpeg", "png", "pdf"]}]}	\N	\N	2026-11-17 01:19:11.231431+08	2026-11-17 01:19:11.231431+08
6	5	1	published	Certificate of Residency	Certifies residency at the stated address in Poblacion 9.	PHP 30.00 (demo; confirm with the barangay)	1-2 business days	Residents of Barangay Poblacion 9 only.	Bring an original ID at pickup.	Attach proof of residency after submitting.	{"version": 1, "fields": [{"key": "purpose", "type": "select", "label": "Purpose of request", "required": true, "options": ["School enrollment", "Employment", "Government assistance"]}, {"key": "complete_address", "type": "textarea", "label": "Complete address in the barangay", "required": true, "max_length": 200}, {"key": "months_of_residency", "type": "number", "label": "Months of residency", "required": true}], "attachments": [{"key": "valid_id", "label": "Valid government ID", "required": true, "max_mb": 5, "accept": ["jpg", "jpeg", "png", "pdf"]}, {"key": "proof_of_residency", "label": "Proof of residency (bill or barangay ID)", "required": true, "max_mb": 5, "accept": ["jpg", "jpeg", "png", "pdf"]}]}	\N	\N	2026-11-17 01:19:11.231431+08	2026-11-17 01:19:11.231431+08
7	6	1	published	Certificate of Indigency	Certifies indigency status for assistance applications.	Free (demo; confirm with the barangay)	3-5 business days	Low-income residents of Barangay Poblacion 9.	Bring an original ID at pickup.	Attach a valid ID after submitting.	{"version": 1, "fields": [{"key": "purpose", "type": "select", "label": "Purpose of request", "required": true, "options": ["Medical assistance", "Educational assistance", "Other"]}, {"key": "monthly_income", "type": "number", "label": "Monthly household income (PHP)", "required": true}, {"key": "household_size", "type": "number", "label": "Number of people in the household", "required": false}], "attachments": [{"key": "valid_id", "label": "Valid government ID", "required": true, "max_mb": 5, "accept": ["jpg", "jpeg", "png", "pdf"]}]}	\N	\N	2026-11-17 01:19:11.231431+08	2026-11-17 01:19:11.231431+08
8	7	1	published	Barangay Clearance	Barangay La Union clearance for employment and local transactions.	PHP 75.00 (demo; confirm with the barangay)	Same day if filed before 2:00 PM	Residents of Barangay La Union only.	Claim at the barangay hall window 2.	La Union requires a cedula copy and a photo of your barangay ID.	{"version": 1, "fields": [{"key": "purpose", "type": "text", "label": "Purpose of request", "required": true, "max_length": 120}, {"key": "contact_number", "type": "text", "label": "Contact number", "required": true, "max_length": 30}, {"key": "years_in_barangay", "type": "number", "label": "Years living in La Union", "required": false}, {"key": "release_mode", "type": "select", "label": "How will you claim it?", "required": true, "options": ["Pick up at barangay hall", "Authorized representative"]}], "attachments": [{"key": "barangay_id_photo", "label": "Photo of your barangay ID", "required": true, "max_mb": 3, "accept": ["jpg", "jpeg", "png"]}, {"key": "cedula_copy", "label": "Copy of your cedula", "required": true, "max_mb": 5, "accept": ["jpg", "jpeg", "png", "pdf"]}]}	\N	\N	2026-11-17 01:19:11.240018+08	2026-11-17 01:19:11.240018+08
9	8	1	published	Certificate of Residency	Certifies residency in Barangay La Union.	PHP 40.00 (demo; confirm with the barangay)	2 business days	Residents of Barangay La Union only.	Claim at the barangay hall.	No file upload is required for residency in La Union.	{"version": 1, "fields": [{"key": "complete_address", "type": "text", "label": "Complete address", "required": true, "max_length": 200}, {"key": "years_of_residency", "type": "number", "label": "Years of residency", "required": true}], "attachments": [{"key": "supporting_document", "label": "Supporting document (optional)", "required": false, "max_mb": 5, "accept": ["jpg", "jpeg", "png", "pdf"]}]}	\N	\N	2026-11-17 01:19:11.240018+08	2026-11-17 01:19:11.240018+08
10	9	1	published	Certificate of Indigency	Certifies indigency for assistance in Barangay La Union.	Free (demo; confirm with the barangay)	3 business days	Low-income residents of Barangay La Union.	Claim at the barangay hall.	Attach a valid ID after submitting.	{"version": 1, "fields": [{"key": "household_income", "type": "number", "label": "Monthly household income (PHP)", "required": true}, {"key": "household_size", "type": "number", "label": "Number of people in the household", "required": true}], "attachments": [{"key": "valid_id", "label": "Valid government ID", "required": true, "max_mb": 5, "accept": ["jpg", "jpeg", "png", "pdf"]}]}	\N	\N	2026-11-17 01:19:11.240018+08	2026-11-17 01:19:11.240018+08
11	10	1	published	Barangay Clearance	Official certification of good standing within Barangay Poblacion 9.	PHP 50.00 (demo; confirm with the barangay)	2-3 business days	Residents of Barangay Poblacion 9 only.	Bring an original ID at pickup. Wait for the Ready for Pickup notice.	Answer every required field, then attach a clear photo of your ID after submitting.	{"version": 1, "fields": [{"key": "purpose", "type": "select", "label": "Purpose of request", "required": true, "options": ["Employment", "Scholarship", "Business permit", "Other"]}, {"key": "complete_address", "type": "textarea", "label": "Complete address in the barangay", "required": true, "max_length": 200}, {"key": "years_of_residency", "type": "number", "label": "Years of residency", "required": true}, {"key": "birthdate", "type": "date", "label": "Birthdate", "required": true}, {"key": "information_is_true", "type": "checkbox", "label": "I certify the information above is true", "required": true}], "attachments": [{"key": "valid_id", "label": "Valid government ID", "required": true, "max_mb": 5, "accept": ["jpg", "jpeg", "png", "pdf"]}, {"key": "proof_of_residency", "label": "Proof of residency", "required": false, "max_mb": 5, "accept": ["jpg", "jpeg", "png", "pdf"]}]}	\N	\N	2026-11-17 01:19:11.24848+08	2026-11-17 01:19:11.24848+08
12	11	1	published	Certificate of Residency	Certifies residency at the stated address in Poblacion 9.	PHP 30.00 (demo; confirm with the barangay)	1-2 business days	Residents of Barangay Poblacion 9 only.	Bring an original ID at pickup.	Attach proof of residency after submitting.	{"version": 1, "fields": [{"key": "purpose", "type": "select", "label": "Purpose of request", "required": true, "options": ["School enrollment", "Employment", "Government assistance"]}, {"key": "complete_address", "type": "textarea", "label": "Complete address in the barangay", "required": true, "max_length": 200}, {"key": "months_of_residency", "type": "number", "label": "Months of residency", "required": true}], "attachments": [{"key": "valid_id", "label": "Valid government ID", "required": true, "max_mb": 5, "accept": ["jpg", "jpeg", "png", "pdf"]}, {"key": "proof_of_residency", "label": "Proof of residency (bill or barangay ID)", "required": true, "max_mb": 5, "accept": ["jpg", "jpeg", "png", "pdf"]}]}	\N	\N	2026-11-17 01:19:11.24848+08	2026-11-17 01:19:11.24848+08
13	12	1	published	Certificate of Indigency	Certifies indigency status for assistance applications.	Free (demo; confirm with the barangay)	3-5 business days	Low-income residents of Barangay Poblacion 9.	Bring an original ID at pickup.	Attach a valid ID after submitting.	{"version": 1, "fields": [{"key": "purpose", "type": "select", "label": "Purpose of request", "required": true, "options": ["Medical assistance", "Educational assistance", "Other"]}, {"key": "monthly_income", "type": "number", "label": "Monthly household income (PHP)", "required": true}, {"key": "household_size", "type": "number", "label": "Number of people in the household", "required": false}], "attachments": [{"key": "valid_id", "label": "Valid government ID", "required": true, "max_mb": 5, "accept": ["jpg", "jpeg", "png", "pdf"]}]}	\N	\N	2026-11-17 01:19:11.24848+08	2026-11-17 01:19:11.24848+08
14	13	1	published	Barangay Clearance	Official certification of good standing within Barangay Poblacion 9.	PHP 50.00 (demo; confirm with the barangay)	2-3 business days	Residents of Barangay Poblacion 9 only.	Bring an original ID at pickup. Wait for the Ready for Pickup notice.	Answer every required field, then attach a clear photo of your ID after submitting.	{"version": 1, "fields": [{"key": "purpose", "type": "select", "label": "Purpose of request", "required": true, "options": ["Employment", "Scholarship", "Business permit", "Other"]}, {"key": "complete_address", "type": "textarea", "label": "Complete address in the barangay", "required": true, "max_length": 200}, {"key": "years_of_residency", "type": "number", "label": "Years of residency", "required": true}, {"key": "birthdate", "type": "date", "label": "Birthdate", "required": true}, {"key": "information_is_true", "type": "checkbox", "label": "I certify the information above is true", "required": true}], "attachments": [{"key": "valid_id", "label": "Valid government ID", "required": true, "max_mb": 5, "accept": ["jpg", "jpeg", "png", "pdf"]}, {"key": "proof_of_residency", "label": "Proof of residency", "required": false, "max_mb": 5, "accept": ["jpg", "jpeg", "png", "pdf"]}]}	\N	\N	2026-11-17 01:19:11.256772+08	2026-11-17 01:19:11.256772+08
15	14	1	published	Certificate of Residency	Certifies residency at the stated address in Poblacion 9.	PHP 30.00 (demo; confirm with the barangay)	1-2 business days	Residents of Barangay Poblacion 9 only.	Bring an original ID at pickup.	Attach proof of residency after submitting.	{"version": 1, "fields": [{"key": "purpose", "type": "select", "label": "Purpose of request", "required": true, "options": ["School enrollment", "Employment", "Government assistance"]}, {"key": "complete_address", "type": "textarea", "label": "Complete address in the barangay", "required": true, "max_length": 200}, {"key": "months_of_residency", "type": "number", "label": "Months of residency", "required": true}], "attachments": [{"key": "valid_id", "label": "Valid government ID", "required": true, "max_mb": 5, "accept": ["jpg", "jpeg", "png", "pdf"]}, {"key": "proof_of_residency", "label": "Proof of residency (bill or barangay ID)", "required": true, "max_mb": 5, "accept": ["jpg", "jpeg", "png", "pdf"]}]}	\N	\N	2026-11-17 01:19:11.256772+08	2026-11-17 01:19:11.256772+08
16	15	1	published	Certificate of Indigency	Certifies indigency status for assistance applications.	Free (demo; confirm with the barangay)	3-5 business days	Low-income residents of Barangay Poblacion 9.	Bring an original ID at pickup.	Attach a valid ID after submitting.	{"version": 1, "fields": [{"key": "purpose", "type": "select", "label": "Purpose of request", "required": true, "options": ["Medical assistance", "Educational assistance", "Other"]}, {"key": "monthly_income", "type": "number", "label": "Monthly household income (PHP)", "required": true}, {"key": "household_size", "type": "number", "label": "Number of people in the household", "required": false}], "attachments": [{"key": "valid_id", "label": "Valid government ID", "required": true, "max_mb": 5, "accept": ["jpg", "jpeg", "png", "pdf"]}]}	\N	\N	2026-11-17 01:19:11.256772+08	2026-11-17 01:19:11.256772+08
\.


--
-- Data for Name: document_types; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.document_types (id, name, is_active, created_at, updated_at, barangay_id, published_version_id) FROM stdin;
1	Barangay Clearance	t	2026-10-16 15:13:31.67263+08	2026-10-16 15:13:31.672634+08	1	1
2	Certificate of Residency	t	2026-10-16 15:13:31.692594+08	2026-10-16 15:13:31.692597+08	1	2
3	Certificate of Indigency	t	2026-10-16 15:13:31.696749+08	2026-10-16 15:13:31.696752+08	1	3
4	Barangay Clearance	t	2026-11-17 01:19:11.232452+08	2026-11-17 01:19:11.235283+08	19	5
5	Certificate of Residency	t	2026-11-17 01:19:11.235752+08	2026-11-17 01:19:11.237865+08	19	6
6	Certificate of Indigency	t	2026-11-17 01:19:11.23827+08	2026-11-17 01:19:11.24084+08	19	7
7	Barangay Clearance	t	2026-11-17 01:19:11.241239+08	2026-11-17 01:19:11.243503+08	14	8
8	Certificate of Residency	t	2026-11-17 01:19:11.243867+08	2026-11-17 01:19:11.246446+08	14	9
9	Certificate of Indigency	t	2026-11-17 01:19:11.246814+08	2026-11-17 01:19:11.249288+08	14	10
10	Barangay Clearance	t	2026-11-17 01:19:11.249644+08	2026-11-17 01:19:11.252395+08	28	11
11	Certificate of Residency	t	2026-11-17 01:19:11.252722+08	2026-11-17 01:19:11.255031+08	28	12
12	Certificate of Indigency	t	2026-11-17 01:19:11.255314+08	2026-11-17 01:19:11.25755+08	28	13
13	Barangay Clearance	t	2026-11-17 01:19:11.257905+08	2026-11-17 01:19:11.260265+08	3	14
14	Certificate of Residency	t	2026-11-17 01:19:11.260618+08	2026-11-17 01:19:11.262932+08	3	15
15	Certificate of Indigency	t	2026-11-17 01:19:11.263218+08	2026-11-17 01:19:11.278968+08	3	16
\.


--
-- Data for Name: identity_verifications; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.identity_verifications (id, user_id, barangay_id, policy_version, status, id_type, id_front_path, id_back_path, selfie_path, proof_of_residency_path, id_number_hmac, id_number_last4, extracted_fields, match_score, match_details, reviewer_user_id, reviewed_at, decision_reason, submitted_at, created_at) FROM stdin;
\.


--
-- Data for Name: ip_blocks; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.ip_blocks (id, ip_address, failures, blocked_until, created_at, updated_at) FROM stdin;
\.


--
-- Data for Name: login_attempts; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.login_attempts (id, user_id, username_typed, ip_address, user_agent, success, reason, created_at) FROM stdin;
\.


--
-- Data for Name: notifications; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.notifications (id, user_id, request_id, title, body, is_read, created_at, barangay_id) FROM stdin;
1	1	1	Request is under review	Your request is now being reviewed by staff.	f	2026-10-16 15:22:41.570517+08	1
2	1	1	Request is processing	Your request was approved for processing.	f	2026-10-16 15:22:41.593574+08	1
3	1	1	Ready for pickup	Your document is ready. Check the pickup instructions.	f	2026-10-16 15:22:41.60511+08	1
4	1	1	Request completed	Your request was marked as completed.	f	2026-10-16 15:22:41.615437+08	1
\.


--
-- Data for Name: otp_codes; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.otp_codes (id, user_id, purpose, code_hash, challenge, expires_at, attempts, used_at, created_at) FROM stdin;
\.


--
-- Data for Name: password_history; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.password_history (id, user_id, password_hash, created_at) FROM stdin;
1	5	scrypt:32768:8:1$4DH9KQxE72jtOPcp$48a89a01064c56c10c0472d12da2ff1942caf81632ee507dd5698edb36fda57953cf0e27dc9c6db6cc1a59edd6a457f697a2356549f4a9c7029be94618d01d5f	2026-11-17 01:19:09.446706+08
2	2	scrypt:32768:8:1$0NRMCJIbsAcgrQE0$ebaac68cd319bcf1626b900dc00c9041b919d262fccf164cb32888008531216528153047efdf8fc0b75ff90ba694856ddff83285357634d259b4801e44151501	2026-11-17 01:19:09.813771+08
3	6	scrypt:32768:8:1$o7rEEAScv1faTYg7$29194c0f0d619ce54163394da8b9da8a440711086d88456ef6f289812c71c4e040fdb9971bd05bf1882e343bfbd9f995ed7982a9b59905cf8458dfcf56296278	2026-11-17 01:19:10.175694+08
4	7	scrypt:32768:8:1$xzn1JpTi82OvaPrP$8ba6a458619bf010f97535ebb692fbecaf08d211f396bf557efa9ed9bc35390dfe967da8bd2f8a7d3a9ab6693debac0f0c335dd7657bd1969884fd8c59b9f488	2026-11-17 01:19:10.537533+08
5	8	scrypt:32768:8:1$F7raTjrmxfsKyOrI$d224b9770eb43e7e247040db94b8ded2cf6c319bb27a155805bf0553b6eb5a7bdc51309f42cf2bc6f4ff5723a5155bd960fc4df805d5e344b1059db7f16887be	2026-11-17 01:19:10.824362+08
6	3	scrypt:32768:8:1$ywCc4mIQueWqzWr3$bea6b9b27bab005b0d848ca7818fbbdc7cb4eac4807fd8680d7733400749a969955d00a27c45f69a9955abf8c3e78aa273e99150a77e2bd7e56d730001dff9dd	2026-11-17 01:19:11.217802+08
\.


--
-- Data for Name: request_attachments; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.request_attachments (id, request_id, file_name, mime_type, size_bytes, storage_path, uploaded_by_user_id, created_at, requirement_key) FROM stdin;
1	1	proof.pdf	application/pdf	14	1_7a44d601e7784b5688590739654cf5b8.pdf	1	2026-10-16 15:22:41.530788+08	\N
2	2	live.pdf	application/pdf	13	2_1a29c5d77acb4df38bb6a050ab28a731.pdf	4	2026-10-16 15:33:24.935491+08	\N
\.


--
-- Data for Name: request_status_history; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.request_status_history (id, request_id, actor_user_id, prev_status, new_status, remarks, created_at) FROM stdin;
1	1	1	\N	Submitted	\N	2026-10-16 15:22:41.486393+08
2	1	2	Submitted	Under Review	\N	2026-10-16 15:22:41.584702+08
3	1	2	Under Review	Processing	\N	2026-10-16 15:22:41.593986+08
4	1	2	Processing	Ready for Pickup	\N	2026-10-16 15:22:41.605785+08
5	1	2	Ready for Pickup	Completed	\N	2026-10-16 15:22:41.616066+08
6	2	4	\N	Submitted	\N	2026-10-16 15:33:24.900359+08
\.


--
-- Data for Name: resident_profiles; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.resident_profiles (id, user_id, full_name, address, contact_number, created_at, updated_at, birthdate, purok, street, barangay_name, municipality, province, country, zip_code, civil_status, purok_zone, years_of_residency, household_size, government_id_encrypted, government_id_last4, government_id_type) FROM stdin;
1	1	Maria Santos	18 Sampaguita St., Brgy. Mabini	0917 123 4567	2026-10-16 15:13:31.457778+08	2026-10-16 15:13:31.457781+08	\N	\N	\N	\N	\N	\N	\N	\N	\N	\N	\N	\N	\N	\N	\N
2	4	Phase Six	6 Live St.	\N	2026-10-16 15:33:24.764618+08	2026-10-16 15:33:24.764621+08	\N	\N	\N	\N	\N	\N	\N	\N	\N	\N	\N	\N	\N	\N	\N
3	5	Maria Santos	18 Sampaguita St., Poblacion 9	0917 123 4567	2026-11-17 01:19:09.448132+08	2026-11-17 01:19:09.448134+08	\N	\N	\N	\N	\N	\N	\N	\N	\N	\N	\N	\N	\N	\N	\N
4	7	Lito Manalo	7 Mabini St., La Union	0918 222 3333	2026-11-17 01:19:10.537974+08	2026-11-17 01:19:10.537976+08	\N	\N	\N	\N	\N	\N	\N	\N	\N	\N	\N	\N	\N	\N	\N
\.


--
-- Data for Name: roles; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.roles (id, name, description) FROM stdin;
1	resident	Barangay residents (self-register)
2	staff	Authorized barangay staff (provisioned)
3	admin	System administrators
4	super_admin	Platform administrators (no barangay)
\.


--
-- Data for Name: security_flags; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.security_flags (id, pattern, severity, target, details, flag_date, created_at) FROM stdin;
\.


--
-- Data for Name: security_sessions; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.security_sessions (id, user_id, purpose, csrf_token, ip_address, user_agent, created_at, last_seen_at, expires_at, revoked_at) FROM stdin;
\.


--
-- Data for Name: users; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.users (id, email, password_hash, role_id, is_active, created_at, updated_at, barangay_id, permissions, verification_status, consent_version, consent_at, username, id_number, first_name, middle_name, family_name, name_extension, email_verified, failed_login_count, lockout_tier, locked_until, last_login_at) FROM stdin;
7	launion.resident@example.com	scrypt:32768:8:1$xzn1JpTi82OvaPrP$8ba6a458619bf010f97535ebb692fbecaf08d211f396bf557efa9ed9bc35390dfe967da8bd2f8a7d3a9ab6693debac0f0c335dd7657bd1969884fd8c59b9f488	1	t	2026-11-17 01:19:10.173934+08	2026-11-17 01:19:10.173938+08	14	\N	not_required	privacy-2026-11	2026-11-17 01:19:09.058527+08	litomanalo	2023-0104	Lito	\N	Manalo	\N	t	0	0	\N	\N
8	launion.staff@example.com	scrypt:32768:8:1$F7raTjrmxfsKyOrI$d224b9770eb43e7e247040db94b8ded2cf6c319bb27a155805bf0553b6eb5a7bdc51309f42cf2bc6f4ff5723a5155bd960fc4df805d5e344b1059db7f16887be	2	t	2026-11-17 01:19:10.535491+08	2026-11-17 01:19:10.535496+08	14	\N	not_required	privacy-2026-11	2026-11-17 01:19:09.058527+08	launionstaff	2023-0105	La Union	\N	Staff	\N	t	0	0	\N	\N
3	admin@example.com	scrypt:32768:8:1$ywCc4mIQueWqzWr3$bea6b9b27bab005b0d848ca7818fbbdc7cb4eac4807fd8680d7733400749a969955d00a27c45f69a9955abf8c3e78aa273e99150a77e2bd7e56d730001dff9dd	4	t	2026-10-16 15:13:31.665919+08	2026-11-17 01:19:10.822723+08	\N	\N	not_required	privacy-2026-11	2026-11-17 01:19:09.058527+08	platformadmin	2023-0106	Platform	\N	Admin	\N	t	0	0	\N	\N
1	maria.santos@example.com	scrypt:32768:8:1$TD4NzVsAcRQWoT4U$40ec67bf510bf313dbb8b7af65a61cf80417584a3d6375af89b08b7788402c565f4627fb90f77090fb795198c42a42c37fb60f1faffa6aeeeaf4b9234e1e39d4	1	t	2026-10-16 15:13:31.44572+08	2026-11-17 01:19:11.287304+08	1	\N	not_submitted	\N	\N	\N	\N	\N	\N	\N	\N	f	0	0	\N	\N
2	alex.rivera@example.com	scrypt:32768:8:1$0NRMCJIbsAcgrQE0$ebaac68cd319bcf1626b900dc00c9041b919d262fccf164cb32888008531216528153047efdf8fc0b75ff90ba694856ddff83285357634d259b4801e44151501	2	t	2026-10-16 15:13:31.564133+08	2026-11-17 01:19:11.287307+08	1	\N	not_submitted	privacy-2026-11	2026-11-17 01:19:09.058527+08	alexrivera	2023-0102	Alex	\N	Rivera	\N	t	0	0	\N	\N
4	phase6.live@example.com	scrypt:32768:8:1$GUAtZz3HS8hgRWGX$b2c5b2c36827d6d76edee4feee04bdf7fd782eb3f0a485546254033e512ebd80bfc439224d0aac58a4b50a0cbba3e55eac010f5f6a3dd285422f1c98623754e7	1	t	2026-10-16 15:33:24.756407+08	2026-11-17 01:19:11.287308+08	1	\N	not_submitted	\N	\N	\N	\N	\N	\N	\N	\N	f	0	0	\N	\N
5	maria.santos@example.com	scrypt:32768:8:1$4DH9KQxE72jtOPcp$48a89a01064c56c10c0472d12da2ff1942caf81632ee507dd5698edb36fda57953cf0e27dc9c6db6cc1a59edd6a457f697a2356549f4a9c7029be94618d01d5f	1	t	2026-11-17 01:19:09.157449+08	2026-11-17 01:19:11.287308+08	1	\N	not_submitted	privacy-2026-11	2026-11-17 01:19:09.058527+08	mariasantos	2023-0101	Maria	\N	Santos	\N	t	0	0	\N	\N
6	p9.admin@example.com	scrypt:32768:8:1$o7rEEAScv1faTYg7$29194c0f0d619ce54163394da8b9da8a440711086d88456ef6f289812c71c4e040fdb9971bd05bf1882e343bfbd9f995ed7982a9b59905cf8458dfcf56296278	3	t	2026-11-17 01:19:09.811804+08	2026-11-17 01:19:11.287309+08	1	\N	not_submitted	privacy-2026-11	2026-11-17 01:19:09.058527+08	p9admin	2023-0103	Poblacion	\N	Admin	\N	t	0	0	\N	\N
\.


--
-- Name: activity_log_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.activity_log_id_seq', 1, true);


--
-- Name: audit_logs_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.audit_logs_id_seq', 4, true);


--
-- Name: auth_questions_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.auth_questions_id_seq', 18, true);


--
-- Name: barangays_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.barangays_id_seq', 31, true);


--
-- Name: document_requests_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.document_requests_id_seq', 2, true);


--
-- Name: document_requirements_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.document_requirements_id_seq', 7, true);


--
-- Name: document_type_versions_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.document_type_versions_id_seq', 16, true);


--
-- Name: document_types_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.document_types_id_seq', 15, true);


--
-- Name: identity_verifications_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.identity_verifications_id_seq', 1, false);


--
-- Name: ip_blocks_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.ip_blocks_id_seq', 1, false);


--
-- Name: login_attempts_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.login_attempts_id_seq', 1, false);


--
-- Name: notifications_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.notifications_id_seq', 4, true);


--
-- Name: otp_codes_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.otp_codes_id_seq', 1, false);


--
-- Name: password_history_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.password_history_id_seq', 6, true);


--
-- Name: request_attachments_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.request_attachments_id_seq', 2, true);


--
-- Name: request_status_history_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.request_status_history_id_seq', 6, true);


--
-- Name: resident_profiles_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.resident_profiles_id_seq', 4, true);


--
-- Name: roles_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.roles_id_seq', 4, true);


--
-- Name: security_flags_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.security_flags_id_seq', 1, false);


--
-- Name: users_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.users_id_seq', 8, true);


--
-- Name: activity_log activity_log_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.activity_log
    ADD CONSTRAINT activity_log_pkey PRIMARY KEY (id);


--
-- Name: alembic_version alembic_version_pkc; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.alembic_version
    ADD CONSTRAINT alembic_version_pkc PRIMARY KEY (version_num);


--
-- Name: audit_logs audit_logs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.audit_logs
    ADD CONSTRAINT audit_logs_pkey PRIMARY KEY (id);


--
-- Name: auth_questions auth_questions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_questions
    ADD CONSTRAINT auth_questions_pkey PRIMARY KEY (id);


--
-- Name: barangays barangays_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.barangays
    ADD CONSTRAINT barangays_pkey PRIMARY KEY (id);


--
-- Name: document_requests document_requests_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.document_requests
    ADD CONSTRAINT document_requests_pkey PRIMARY KEY (id);


--
-- Name: document_requirements document_requirements_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.document_requirements
    ADD CONSTRAINT document_requirements_pkey PRIMARY KEY (id);


--
-- Name: document_type_versions document_type_versions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.document_type_versions
    ADD CONSTRAINT document_type_versions_pkey PRIMARY KEY (id);


--
-- Name: document_types document_types_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.document_types
    ADD CONSTRAINT document_types_pkey PRIMARY KEY (id);


--
-- Name: identity_verifications identity_verifications_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.identity_verifications
    ADD CONSTRAINT identity_verifications_pkey PRIMARY KEY (id);


--
-- Name: ip_blocks ip_blocks_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ip_blocks
    ADD CONSTRAINT ip_blocks_pkey PRIMARY KEY (id);


--
-- Name: login_attempts login_attempts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.login_attempts
    ADD CONSTRAINT login_attempts_pkey PRIMARY KEY (id);


--
-- Name: notifications notifications_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.notifications
    ADD CONSTRAINT notifications_pkey PRIMARY KEY (id);


--
-- Name: otp_codes otp_codes_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.otp_codes
    ADD CONSTRAINT otp_codes_pkey PRIMARY KEY (id);


--
-- Name: password_history password_history_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.password_history
    ADD CONSTRAINT password_history_pkey PRIMARY KEY (id);


--
-- Name: request_attachments request_attachments_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.request_attachments
    ADD CONSTRAINT request_attachments_pkey PRIMARY KEY (id);


--
-- Name: request_status_history request_status_history_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.request_status_history
    ADD CONSTRAINT request_status_history_pkey PRIMARY KEY (id);


--
-- Name: resident_profiles resident_profiles_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.resident_profiles
    ADD CONSTRAINT resident_profiles_pkey PRIMARY KEY (id);


--
-- Name: resident_profiles resident_profiles_user_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.resident_profiles
    ADD CONSTRAINT resident_profiles_user_id_key UNIQUE (user_id);


--
-- Name: roles roles_name_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.roles
    ADD CONSTRAINT roles_name_key UNIQUE (name);


--
-- Name: roles roles_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.roles
    ADD CONSTRAINT roles_pkey PRIMARY KEY (id);


--
-- Name: security_flags security_flags_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.security_flags
    ADD CONSTRAINT security_flags_pkey PRIMARY KEY (id);


--
-- Name: security_sessions security_sessions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.security_sessions
    ADD CONSTRAINT security_sessions_pkey PRIMARY KEY (id);


--
-- Name: auth_questions uq_auth_questions_user_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_questions
    ADD CONSTRAINT uq_auth_questions_user_key UNIQUE (user_id, question_key);


--
-- Name: document_type_versions uq_document_type_versions_number; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.document_type_versions
    ADD CONSTRAINT uq_document_type_versions_number UNIQUE (document_type_id, version_number);


--
-- Name: document_types uq_document_types_barangay_name; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.document_types
    ADD CONSTRAINT uq_document_types_barangay_name UNIQUE (barangay_id, name);


--
-- Name: ip_blocks uq_ip_blocks_address; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ip_blocks
    ADD CONSTRAINT uq_ip_blocks_address UNIQUE (ip_address);


--
-- Name: otp_codes uq_otp_codes_challenge; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.otp_codes
    ADD CONSTRAINT uq_otp_codes_challenge UNIQUE (challenge);


--
-- Name: document_requests uq_requests_resident_client_token; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.document_requests
    ADD CONSTRAINT uq_requests_resident_client_token UNIQUE (resident_user_id, client_token);


--
-- Name: security_flags uq_security_flags_day; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.security_flags
    ADD CONSTRAINT uq_security_flags_day UNIQUE (pattern, target, flag_date);


--
-- Name: users users_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT users_pkey PRIMARY KEY (id);


--
-- Name: ix_activity_event_time; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_activity_event_time ON public.activity_log USING btree (event_type, created_at);


--
-- Name: ix_activity_log_created_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_activity_log_created_at ON public.activity_log USING btree (created_at);


--
-- Name: ix_activity_log_event_type; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_activity_log_event_type ON public.activity_log USING btree (event_type);


--
-- Name: ix_activity_log_ip_address; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_activity_log_ip_address ON public.activity_log USING btree (ip_address);


--
-- Name: ix_activity_log_user_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_activity_log_user_id ON public.activity_log USING btree (user_id);


--
-- Name: ix_activity_log_username_typed; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_activity_log_username_typed ON public.activity_log USING btree (username_typed);


--
-- Name: ix_audit_logs_action; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_audit_logs_action ON public.audit_logs USING btree (action);


--
-- Name: ix_audit_logs_actor_user_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_audit_logs_actor_user_id ON public.audit_logs USING btree (actor_user_id);


--
-- Name: ix_audit_logs_barangay_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_audit_logs_barangay_id ON public.audit_logs USING btree (barangay_id);


--
-- Name: ix_auth_questions_user_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_auth_questions_user_id ON public.auth_questions USING btree (user_id);


--
-- Name: ix_barangays_psgc_code; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ix_barangays_psgc_code ON public.barangays USING btree (psgc_code);


--
-- Name: ix_barangays_slug; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ix_barangays_slug ON public.barangays USING btree (slug);


--
-- Name: ix_document_requests_barangay_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_document_requests_barangay_id ON public.document_requests USING btree (barangay_id);


--
-- Name: ix_document_requests_client_token; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_document_requests_client_token ON public.document_requests USING btree (client_token);


--
-- Name: ix_document_requests_document_type_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_document_requests_document_type_id ON public.document_requests USING btree (document_type_id);


--
-- Name: ix_document_requests_document_type_version_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_document_requests_document_type_version_id ON public.document_requests USING btree (document_type_version_id);


--
-- Name: ix_document_requests_reference_number; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ix_document_requests_reference_number ON public.document_requests USING btree (reference_number);


--
-- Name: ix_document_requests_resident_user_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_document_requests_resident_user_id ON public.document_requests USING btree (resident_user_id);


--
-- Name: ix_document_requests_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_document_requests_status ON public.document_requests USING btree (status);


--
-- Name: ix_document_requirements_document_type_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_document_requirements_document_type_id ON public.document_requirements USING btree (document_type_id);


--
-- Name: ix_document_type_versions_document_type_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_document_type_versions_document_type_id ON public.document_type_versions USING btree (document_type_id);


--
-- Name: ix_document_types_barangay_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_document_types_barangay_id ON public.document_types USING btree (barangay_id);


--
-- Name: ix_document_types_published_version_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_document_types_published_version_id ON public.document_types USING btree (published_version_id);


--
-- Name: ix_identity_verifications_barangay_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_identity_verifications_barangay_id ON public.identity_verifications USING btree (barangay_id);


--
-- Name: ix_identity_verifications_id_number_hmac; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_identity_verifications_id_number_hmac ON public.identity_verifications USING btree (id_number_hmac);


--
-- Name: ix_identity_verifications_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_identity_verifications_status ON public.identity_verifications USING btree (status);


--
-- Name: ix_identity_verifications_user_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_identity_verifications_user_id ON public.identity_verifications USING btree (user_id);


--
-- Name: ix_ip_blocks_ip_address; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ix_ip_blocks_ip_address ON public.ip_blocks USING btree (ip_address);


--
-- Name: ix_login_attempts_ip_time; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_login_attempts_ip_time ON public.login_attempts USING btree (ip_address, created_at);


--
-- Name: ix_login_attempts_user_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_login_attempts_user_id ON public.login_attempts USING btree (user_id);


--
-- Name: ix_login_attempts_username_time; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_login_attempts_username_time ON public.login_attempts USING btree (username_typed, created_at);


--
-- Name: ix_login_attempts_username_typed; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_login_attempts_username_typed ON public.login_attempts USING btree (username_typed);


--
-- Name: ix_notifications_barangay_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_notifications_barangay_id ON public.notifications USING btree (barangay_id);


--
-- Name: ix_notifications_user_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_notifications_user_id ON public.notifications USING btree (user_id);


--
-- Name: ix_otp_codes_challenge; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ix_otp_codes_challenge ON public.otp_codes USING btree (challenge);


--
-- Name: ix_otp_codes_user_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_otp_codes_user_id ON public.otp_codes USING btree (user_id);


--
-- Name: ix_otp_user_purpose; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_otp_user_purpose ON public.otp_codes USING btree (user_id, purpose);


--
-- Name: ix_password_history_user_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_password_history_user_id ON public.password_history USING btree (user_id);


--
-- Name: ix_request_attachments_request_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_request_attachments_request_id ON public.request_attachments USING btree (request_id);


--
-- Name: ix_request_attachments_requirement_key; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_request_attachments_requirement_key ON public.request_attachments USING btree (requirement_key);


--
-- Name: ix_request_status_history_request_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_request_status_history_request_id ON public.request_status_history USING btree (request_id);


--
-- Name: ix_requests_barangay_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_requests_barangay_status ON public.document_requests USING btree (barangay_id, status);


--
-- Name: ix_requests_resident_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_requests_resident_status ON public.document_requests USING btree (resident_user_id, status);


--
-- Name: ix_security_sessions_user_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_security_sessions_user_id ON public.security_sessions USING btree (user_id);


--
-- Name: ix_users_barangay_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_users_barangay_id ON public.users USING btree (barangay_id);


--
-- Name: ix_users_email; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ix_users_email ON public.users USING btree (email);


--
-- Name: ix_users_id_number; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ix_users_id_number ON public.users USING btree (id_number);


--
-- Name: ix_users_username; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ix_users_username ON public.users USING btree (username);


--
-- Name: ix_users_verification_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_users_verification_status ON public.users USING btree (verification_status);


--
-- Name: ix_verifications_barangay_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_verifications_barangay_status ON public.identity_verifications USING btree (barangay_id, status);


--
-- Name: activity_log activity_log_append_only; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER activity_log_append_only BEFORE DELETE OR UPDATE ON public.activity_log FOR EACH ROW EXECUTE FUNCTION public.prevent_activity_log_mutation();


--
-- Name: audit_logs audit_logs_actor_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.audit_logs
    ADD CONSTRAINT audit_logs_actor_user_id_fkey FOREIGN KEY (actor_user_id) REFERENCES public.users(id) ON DELETE SET NULL;


--
-- Name: audit_logs audit_logs_request_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.audit_logs
    ADD CONSTRAINT audit_logs_request_id_fkey FOREIGN KEY (request_id) REFERENCES public.document_requests(id) ON DELETE SET NULL;


--
-- Name: document_requests document_requests_document_type_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.document_requests
    ADD CONSTRAINT document_requests_document_type_id_fkey FOREIGN KEY (document_type_id) REFERENCES public.document_types(id) ON DELETE RESTRICT;


--
-- Name: document_requests document_requests_resident_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.document_requests
    ADD CONSTRAINT document_requests_resident_user_id_fkey FOREIGN KEY (resident_user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- Name: document_requirements document_requirements_document_type_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.document_requirements
    ADD CONSTRAINT document_requirements_document_type_id_fkey FOREIGN KEY (document_type_id) REFERENCES public.document_types(id) ON DELETE CASCADE;


--
-- Name: activity_log fk_activity_log_user; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.activity_log
    ADD CONSTRAINT fk_activity_log_user FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE SET NULL;


--
-- Name: audit_logs fk_audit_logs_barangay_id_barangays; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.audit_logs
    ADD CONSTRAINT fk_audit_logs_barangay_id_barangays FOREIGN KEY (barangay_id) REFERENCES public.barangays(id) ON DELETE RESTRICT;


--
-- Name: auth_questions fk_auth_questions_user; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_questions
    ADD CONSTRAINT fk_auth_questions_user FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- Name: document_requests fk_document_requests_barangay_id_barangays; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.document_requests
    ADD CONSTRAINT fk_document_requests_barangay_id_barangays FOREIGN KEY (barangay_id) REFERENCES public.barangays(id) ON DELETE RESTRICT;


--
-- Name: document_requests fk_document_requests_document_type_version_id; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.document_requests
    ADD CONSTRAINT fk_document_requests_document_type_version_id FOREIGN KEY (document_type_version_id) REFERENCES public.document_type_versions(id) ON DELETE RESTRICT;


--
-- Name: document_type_versions fk_document_type_versions_created_by_user_id; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.document_type_versions
    ADD CONSTRAINT fk_document_type_versions_created_by_user_id FOREIGN KEY (created_by_user_id) REFERENCES public.users(id) ON DELETE SET NULL;


--
-- Name: document_type_versions fk_document_type_versions_document_type_id; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.document_type_versions
    ADD CONSTRAINT fk_document_type_versions_document_type_id FOREIGN KEY (document_type_id) REFERENCES public.document_types(id) ON DELETE CASCADE;


--
-- Name: document_type_versions fk_document_type_versions_published_by_user_id; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.document_type_versions
    ADD CONSTRAINT fk_document_type_versions_published_by_user_id FOREIGN KEY (published_by_user_id) REFERENCES public.users(id) ON DELETE SET NULL;


--
-- Name: document_types fk_document_types_barangay_id_barangays; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.document_types
    ADD CONSTRAINT fk_document_types_barangay_id_barangays FOREIGN KEY (barangay_id) REFERENCES public.barangays(id) ON DELETE RESTRICT;


--
-- Name: identity_verifications fk_identity_verifications_barangay; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.identity_verifications
    ADD CONSTRAINT fk_identity_verifications_barangay FOREIGN KEY (barangay_id) REFERENCES public.barangays(id) ON DELETE RESTRICT;


--
-- Name: identity_verifications fk_identity_verifications_reviewer; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.identity_verifications
    ADD CONSTRAINT fk_identity_verifications_reviewer FOREIGN KEY (reviewer_user_id) REFERENCES public.users(id) ON DELETE SET NULL;


--
-- Name: identity_verifications fk_identity_verifications_user; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.identity_verifications
    ADD CONSTRAINT fk_identity_verifications_user FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- Name: login_attempts fk_login_attempts_user; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.login_attempts
    ADD CONSTRAINT fk_login_attempts_user FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE SET NULL;


--
-- Name: notifications fk_notifications_barangay_id_barangays; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.notifications
    ADD CONSTRAINT fk_notifications_barangay_id_barangays FOREIGN KEY (barangay_id) REFERENCES public.barangays(id) ON DELETE RESTRICT;


--
-- Name: otp_codes fk_otp_codes_user; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.otp_codes
    ADD CONSTRAINT fk_otp_codes_user FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- Name: password_history fk_password_history_user; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.password_history
    ADD CONSTRAINT fk_password_history_user FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- Name: security_sessions fk_security_sessions_user; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.security_sessions
    ADD CONSTRAINT fk_security_sessions_user FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- Name: users fk_users_barangay_id_barangays; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT fk_users_barangay_id_barangays FOREIGN KEY (barangay_id) REFERENCES public.barangays(id) ON DELETE RESTRICT;


--
-- Name: notifications notifications_request_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.notifications
    ADD CONSTRAINT notifications_request_id_fkey FOREIGN KEY (request_id) REFERENCES public.document_requests(id) ON DELETE CASCADE;


--
-- Name: notifications notifications_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.notifications
    ADD CONSTRAINT notifications_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- Name: request_attachments request_attachments_request_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.request_attachments
    ADD CONSTRAINT request_attachments_request_id_fkey FOREIGN KEY (request_id) REFERENCES public.document_requests(id) ON DELETE CASCADE;


--
-- Name: request_attachments request_attachments_uploaded_by_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.request_attachments
    ADD CONSTRAINT request_attachments_uploaded_by_user_id_fkey FOREIGN KEY (uploaded_by_user_id) REFERENCES public.users(id) ON DELETE SET NULL;


--
-- Name: request_status_history request_status_history_actor_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.request_status_history
    ADD CONSTRAINT request_status_history_actor_user_id_fkey FOREIGN KEY (actor_user_id) REFERENCES public.users(id) ON DELETE SET NULL;


--
-- Name: request_status_history request_status_history_request_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.request_status_history
    ADD CONSTRAINT request_status_history_request_id_fkey FOREIGN KEY (request_id) REFERENCES public.document_requests(id) ON DELETE CASCADE;


--
-- Name: resident_profiles resident_profiles_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.resident_profiles
    ADD CONSTRAINT resident_profiles_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- Name: users users_role_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT users_role_id_fkey FOREIGN KEY (role_id) REFERENCES public.roles(id) ON DELETE RESTRICT;


--
-- PostgreSQL database dump complete
--

\unrestrict cfiLCgcasgTV4cfwKdhq0wpbODFi3gaUdpDHi87UbjEseLmW7bu19tW8CPDXW9F


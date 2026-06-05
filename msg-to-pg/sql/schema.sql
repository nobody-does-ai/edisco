--
-- PostgreSQL database dump
--

\restrict U56EPXh7H6NPx8wjfXwmFZsXIHGdCwlpla8Vdac8wpLoVh7DFZCcoUgByFCzvnf

-- Dumped from database version 15.18 (Debian 15.18-0+deb12u1)
-- Dumped by pg_dump version 15.18 (Debian 15.18-0+deb12u1)

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET client_encoding = 'SQL_ASCII';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Name: cat_data(); Type: FUNCTION; Schema: public; Owner: claude
--

CREATE FUNCTION public.cat_data() RETURNS TABLE(cat text, descr text)
    LANGUAGE sql IMMUTABLE
    AS $$
  SELECT 'IFI'::text, 'International Fixed Income'::text
  UNION ALL SELECT 'DFI', 'Domestic Fixed Income'
  UNION ALL SELECT 'DE', 'Domestic Equity'
  UNION ALL SELECT 'Cash', 'Cash & Equivalents'
  UNION ALL SELECT 'Alt', 'Alternative'
$$;


ALTER FUNCTION public.cat_data() OWNER TO claude;

--
-- Name: kind_data(); Type: FUNCTION; Schema: public; Owner: claude
--

CREATE FUNCTION public.kind_data() RETURNS TABLE(kind text, descr text)
    LANGUAGE sql IMMUTABLE
    AS $$
  SELECT 'i_div'::text,      'Cash dividend payment'::text
  UNION ALL SELECT 'i_capgain_long',   'Long-term capital gain distribution'
  UNION ALL SELECT 'i_capgain_short',  'Short-term capital gain distribution'
  UNION ALL SELECT 'i_int',       'Interest or daily rate income'
  UNION ALL SELECT 'fee',                   'Advisory or platform fee'
  UNION ALL SELECT 't_out',          'Cash disbursement or withdrawal'
  UNION ALL SELECT 't_in',           'Cash deposit or contribution'
  UNION ALL SELECT 'buy',             'Purchase of units or shares'
  UNION ALL SELECT 'sell',            'Sale of units or shares'
  UNION ALL SELECT 'other',                 'Uncategorized transaction'
$$;


ALTER FUNCTION public.kind_data() OWNER TO claude;

--
-- Name: raw_ignore_md5_collision(); Type: FUNCTION; Schema: public; Owner: nn
--

CREATE FUNCTION public.raw_ignore_md5_collision() RETURNS trigger
    LANGUAGE plpgsql
    AS $_$
    declare
      col name := TG_ARGV[0];
      val text;
      hit integer;
    begin
      val := to_jsonb(NEW) ->> col::text;
      perform pg_advisory_xact_lock(
        hashtext(TG_TABLE_SCHEMA || '.' || TG_TABLE_NAME),
        hashtext(md5(val))
      );

      execute format(
        'select 1 from %I.%I where md5(%I) = md5($1) limit 1',
        TG_TABLE_SCHEMA,
        TG_TABLE_NAME,
        col
      )
      into hit
      using val;

      if hit is not null then
        return null;
      end if;

      return NEW;
    end
    $_$;


ALTER FUNCTION public.raw_ignore_md5_collision() OWNER TO nn;

SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: acct; Type: TABLE; Schema: public; Owner: nn
--

CREATE TABLE public.acct (
    acct text,
    name text
);


ALTER TABLE public.acct OWNER TO nn;

--
-- Name: body; Type: TABLE; Schema: public; Owner: nn
--

CREATE TABLE public.body (
    md5 text NOT NULL,
    source text NOT NULL,
    seq integer NOT NULL,
    line text NOT NULL
);


ALTER TABLE public.body OWNER TO nn;

--
-- Name: cat; Type: VIEW; Schema: public; Owner: claude
--

CREATE VIEW public.cat AS
 SELECT cat_data.cat,
    cat_data.descr
   FROM public.cat_data() cat_data(cat, descr);


ALTER TABLE public.cat OWNER TO claude;

--
-- Name: doc; Type: TABLE; Schema: public; Owner: nn
--

CREATE TABLE public.doc (
    doc integer NOT NULL,
    file text NOT NULL,
    pages integer NOT NULL
);


ALTER TABLE public.doc OWNER TO nn;

--
-- Name: header; Type: TABLE; Schema: public; Owner: nn
--

CREATE TABLE public.header (
    md5 text NOT NULL,
    source text NOT NULL,
    name text NOT NULL,
    value text NOT NULL
);


ALTER TABLE public.header OWNER TO nn;

--
-- Name: imap_uid; Type: TABLE; Schema: public; Owner: nn
--

CREATE TABLE public.imap_uid (
    account text NOT NULL,
    folder text NOT NULL,
    uidvalidity bigint NOT NULL,
    uid bigint NOT NULL,
    md5 text,
    message_id text
);


ALTER TABLE public.imap_uid OWNER TO nn;

--
-- Name: income; Type: TABLE; Schema: public; Owner: nn
--

CREATE TABLE public.income (
    income integer,
    xact integer,
    qtr text,
    acct integer,
    date date,
    sym text,
    kind text,
    amount double precision
);


ALTER TABLE public.income OWNER TO nn;

--
-- Name: inv; Type: TABLE; Schema: public; Owner: nn
--

CREATE TABLE public.inv (
    qtr text,
    acct integer,
    cat text,
    tick text,
    nshares double precision,
    sharep double precision,
    value double precision,
    basis double precision,
    unreal double precision,
    key text
);


ALTER TABLE public.inv OWNER TO nn;

--
-- Name: jsonl; Type: TABLE; Schema: public; Owner: nn
--

CREATE TABLE public.jsonl (
    jsonl text NOT NULL
);


ALTER TABLE public.jsonl OWNER TO nn;

--
-- Name: kind; Type: VIEW; Schema: public; Owner: nn
--

CREATE VIEW public.kind AS
 SELECT kind_data.kind,
    kind_data.descr
   FROM public.kind_data() kind_data(kind, descr);


ALTER TABLE public.kind OWNER TO nn;

--
-- Name: price; Type: TABLE; Schema: public; Owner: nn
--

CREATE TABLE public.price (
    qtr text,
    sym text,
    date date,
    price double precision,
    source text
);


ALTER TABLE public.price OWNER TO nn;

--
-- Name: sec; Type: TABLE; Schema: public; Owner: nn
--

CREATE TABLE public.sec (
    key text,
    name text
);


ALTER TABLE public.sec OWNER TO nn;

--
-- Name: tsv; Type: TABLE; Schema: public; Owner: nn
--

CREATE TABLE public.tsv (
    tsv integer,
    doc integer,
    level integer,
    page_num integer,
    block_num integer,
    par_num integer,
    line_num integer,
    word_num integer,
    left_px integer,
    top_px integer,
    width_px integer,
    height_px integer,
    x_range int4range GENERATED ALWAYS AS (int4range(LEAST(left_px, (left_px + width_px)), GREATEST(left_px, (left_px + width_px)), '[)'::text)) STORED,
    y_range int4range GENERATED ALWAYS AS (int4range(LEAST(top_px, (top_px + height_px)), GREATEST(top_px, (top_px + height_px)), '[)'::text)) STORED,
    conf double precision,
    text text,
    reject integer
);


ALTER TABLE public.tsv OWNER TO nn;

--
-- Name: tsv_tmp; Type: TABLE; Schema: public; Owner: nn
--

CREATE UNLOGGED TABLE public.tsv_tmp (
    doc integer,
    level integer,
    page_num integer,
    block_num integer,
    par_num integer,
    line_num integer,
    word_num integer,
    left_px integer,
    top_px integer,
    width_px integer,
    height_px integer,
    conf double precision,
    text text,
    reject integer
);


ALTER TABLE public.tsv_tmp OWNER TO nn;

--
-- Name: xact; Type: TABLE; Schema: public; Owner: nn
--

CREATE TABLE public.xact (
    sym text NOT NULL,
    qtr text,
    acct integer,
    date timestamp without time zone,
    kind text,
    cparty integer,
    units double precision,
    uprice double precision,
    rate double precision,
    total double precision,
    descr text,
    xact integer NOT NULL
);


ALTER TABLE public.xact OWNER TO nn;

--
-- Name: xmll; Type: TABLE; Schema: public; Owner: nn
--

CREATE TABLE public.xmll (
    xmll text NOT NULL
);


ALTER TABLE public.xmll OWNER TO nn;

--
-- Name: body body_pkey; Type: CONSTRAINT; Schema: public; Owner: nn
--

ALTER TABLE ONLY public.body
    ADD CONSTRAINT body_pkey PRIMARY KEY (md5, seq);


--
-- Name: doc doc_file_key; Type: CONSTRAINT; Schema: public; Owner: nn
--

ALTER TABLE ONLY public.doc
    ADD CONSTRAINT doc_file_key UNIQUE (file);


--
-- Name: doc doc_pkey; Type: CONSTRAINT; Schema: public; Owner: nn
--

ALTER TABLE ONLY public.doc
    ADD CONSTRAINT doc_pkey PRIMARY KEY (doc);


--
-- Name: imap_uid imap_uid_pkey; Type: CONSTRAINT; Schema: public; Owner: nn
--

ALTER TABLE ONLY public.imap_uid
    ADD CONSTRAINT imap_uid_pkey PRIMARY KEY (account, folder, uidvalidity, uid);


--
-- Name: xact xact_pkey; Type: CONSTRAINT; Schema: public; Owner: nn
--

ALTER TABLE ONLY public.xact
    ADD CONSTRAINT xact_pkey PRIMARY KEY (xact);


--
-- Name: header_md5_idx; Type: INDEX; Schema: public; Owner: nn
--

CREATE INDEX header_md5_idx ON public.header USING btree (md5);


--
-- Name: income_income_uq; Type: INDEX; Schema: public; Owner: nn
--

CREATE UNIQUE INDEX income_income_uq ON public.income USING btree (income);


--
-- Name: income_xact_idx; Type: INDEX; Schema: public; Owner: nn
--

CREATE INDEX income_xact_idx ON public.income USING btree (xact);


--
-- Name: jsonl_md5_idx; Type: INDEX; Schema: public; Owner: nn
--

CREATE UNIQUE INDEX jsonl_md5_idx ON public.jsonl USING btree (md5(jsonl));


--
-- Name: sec_key_uq; Type: INDEX; Schema: public; Owner: nn
--

CREATE UNIQUE INDEX sec_key_uq ON public.sec USING btree (key);


--
-- Name: tsv_x_range_gist; Type: INDEX; Schema: public; Owner: nn
--

CREATE INDEX tsv_x_range_gist ON public.tsv USING gist (x_range);


--
-- Name: tsv_y_range_gist; Type: INDEX; Schema: public; Owner: nn
--

CREATE INDEX tsv_y_range_gist ON public.tsv USING gist (y_range);


--
-- Name: xmll_md5_idx; Type: INDEX; Schema: public; Owner: nn
--

CREATE UNIQUE INDEX xmll_md5_idx ON public.xmll USING btree (md5(xmll));


--
-- Name: jsonl jsonl_ignore_md5_collision; Type: TRIGGER; Schema: public; Owner: nn
--

CREATE TRIGGER jsonl_ignore_md5_collision BEFORE INSERT ON public.jsonl FOR EACH ROW EXECUTE FUNCTION public.raw_ignore_md5_collision('jsonl');


--
-- Name: xmll xmll_ignore_md5_collision; Type: TRIGGER; Schema: public; Owner: nn
--

CREATE TRIGGER xmll_ignore_md5_collision BEFORE INSERT ON public.xmll FOR EACH ROW EXECUTE FUNCTION public.raw_ignore_md5_collision('xmll');


--
-- Name: tsv tsv_doc_fkey; Type: FK CONSTRAINT; Schema: public; Owner: nn
--

ALTER TABLE ONLY public.tsv
    ADD CONSTRAINT tsv_doc_fkey FOREIGN KEY (doc) REFERENCES public.doc(doc);


--
-- PostgreSQL database dump complete
--

\unrestrict U56EPXh7H6NPx8wjfXwmFZsXIHGdCwlpla8Vdac8wpLoVh7DFZCcoUgByFCzvnf


--
-- PostgreSQL database dump
--

\restrict jqY3dZVdPdojNtFyEdAdaL4uIdKq3bJdyqyoY8u7kbkA4nQ9XYaZIYd1QYPCjdQ

-- Dumped from database version 15.16 (Debian 15.16-0+deb12u1)
-- Dumped by pg_dump version 15.16 (Debian 15.16-0+deb12u1)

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

SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: acct; Type: TABLE; Schema: public; Owner: claude
--

CREATE TABLE public.acct (
    acct text,
    name text
);


ALTER TABLE public.acct OWNER TO claude;

--
-- Name: cat; Type: VIEW; Schema: public; Owner: claude
--

CREATE VIEW public.cat AS
 SELECT cat_data.cat,
    cat_data.descr
   FROM public.cat_data() cat_data(cat, descr);


ALTER TABLE public.cat OWNER TO claude;

--
-- Name: inv; Type: TABLE; Schema: public; Owner: claude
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


ALTER TABLE public.inv OWNER TO claude;

--
-- Name: kind; Type: VIEW; Schema: public; Owner: claude
--

CREATE VIEW public.kind AS
 SELECT kind_data.kind,
    kind_data.descr
   FROM public.kind_data() kind_data(kind, descr);


ALTER TABLE public.kind OWNER TO claude;

--
-- Name: sec; Type: TABLE; Schema: public; Owner: claude
--

CREATE TABLE public.sec (
    key text,
    name text
);


ALTER TABLE public.sec OWNER TO claude;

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
    descr text
);


ALTER TABLE public.xact OWNER TO nn;

--
-- PostgreSQL database dump complete
--

\unrestrict jqY3dZVdPdojNtFyEdAdaL4uIdKq3bJdyqyoY8u7kbkA4nQ9XYaZIYd1QYPCjdQ


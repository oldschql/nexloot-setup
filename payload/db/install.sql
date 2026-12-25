-- NexLoot 0.63.0: Datenbank für eine Gilde. Erzeugt aus der laufenden Datenbank, ohne Daten. Mehrmals ausführbar.
-- ---- Erweiterungen
set check_function_bodies = off;
set client_min_messages = warning;
create extension if not exists pgcrypto with schema extensions;
create extension if not exists http with schema extensions;
create extension if not exists pg_cron with schema pg_catalog;
create extension if not exists supabase_vault with schema vault;
grant usage on schema public to anon, authenticated, service_role;

-- ---- Tabellen
set check_function_bodies = off;
set client_min_messages = warning;
create sequence if not exists public.nexloot_keys_id_seq;
create sequence if not exists public.nexloot_setups_id_seq;
create sequence if not exists public.nexloot_snapshots_id_seq;
create sequence if not exists public._http_log_id_seq;
create sequence if not exists public.nexloot_milestones_id_seq;
create table if not exists public.nexloot_app_codes (
  uid uuid not null,
  guild text not null,
  code_hash text not null,
  until timestamp with time zone not null,
  constraint nexloot_app_codes_code_hash_key UNIQUE (code_hash),
  constraint nexloot_app_codes_pkey PRIMARY KEY (uid)
);
alter table public.nexloot_app_codes add column if not exists uid uuid;
alter table public.nexloot_app_codes add column if not exists guild text;
alter table public.nexloot_app_codes add column if not exists code_hash text;
alter table public.nexloot_app_codes add column if not exists until timestamp with time zone;
alter table public.nexloot_app_codes enable row level security;
create table if not exists public.nexloot_app_release (
  guild text not null,
  version text not null,
  manifest text not null,
  sig text not null,
  files jsonb not null,
  pub_by text,
  at timestamp with time zone default now() not null,
  constraint nexloot_app_release_pkey PRIMARY KEY (guild)
);
alter table public.nexloot_app_release add column if not exists guild text;
alter table public.nexloot_app_release add column if not exists version text;
alter table public.nexloot_app_release add column if not exists manifest text;
alter table public.nexloot_app_release add column if not exists sig text;
alter table public.nexloot_app_release add column if not exists files jsonb;
alter table public.nexloot_app_release add column if not exists pub_by text;
alter table public.nexloot_app_release add column if not exists at timestamp with time zone default now() not null;
alter table public.nexloot_app_release enable row level security;
create table if not exists public.nexloot_app_tries (
  at timestamp with time zone default now() not null
);
alter table public.nexloot_app_tries add column if not exists at timestamp with time zone default now() not null;
alter table public.nexloot_app_tries enable row level security;
create table if not exists public.nexloot_apps (
  guild text not null,
  app_id text not null,
  name text,
  key_id bigint,
  version text,
  info jsonb default '{}'::jsonb not null,
  synced_at timestamp with time zone,
  seen_at timestamp with time zone default now() not null,
  constraint nexloot_apps_pkey PRIMARY KEY (guild, app_id)
);
alter table public.nexloot_apps add column if not exists guild text;
alter table public.nexloot_apps add column if not exists app_id text;
alter table public.nexloot_apps add column if not exists name text;
alter table public.nexloot_apps add column if not exists key_id bigint;
alter table public.nexloot_apps add column if not exists version text;
alter table public.nexloot_apps add column if not exists info jsonb default '{}'::jsonb not null;
alter table public.nexloot_apps add column if not exists synced_at timestamp with time zone;
alter table public.nexloot_apps add column if not exists seen_at timestamp with time zone default now() not null;
alter table public.nexloot_apps enable row level security;
create table if not exists public.nexloot_boss_loot (
  guild text not null,
  e integer not null,
  item bigint not null,
  boss text,
  inst text,
  c integer default 1 not null,
  first_at bigint,
  last_at bigint,
  up_by text,
  up_at timestamp with time zone default now() not null,
  constraint nexloot_boss_loot_pkey PRIMARY KEY (guild, e, item)
);
alter table public.nexloot_boss_loot add column if not exists guild text;
alter table public.nexloot_boss_loot add column if not exists e integer;
alter table public.nexloot_boss_loot add column if not exists item bigint;
alter table public.nexloot_boss_loot add column if not exists boss text;
alter table public.nexloot_boss_loot add column if not exists inst text;
alter table public.nexloot_boss_loot add column if not exists c integer default 1 not null;
alter table public.nexloot_boss_loot add column if not exists first_at bigint;
alter table public.nexloot_boss_loot add column if not exists last_at bigint;
alter table public.nexloot_boss_loot add column if not exists up_by text;
alter table public.nexloot_boss_loot add column if not exists up_at timestamp with time zone default now() not null;
alter table public.nexloot_boss_loot enable row level security;
create table if not exists public.nexloot_cons (
  guild text not null,
  spec text not null,
  at bigint not null,
  by_name text,
  slots jsonb,
  updated_at timestamp with time zone default now() not null,
  constraint nexloot_cons_pkey PRIMARY KEY (guild, spec)
);
alter table public.nexloot_cons add column if not exists guild text;
alter table public.nexloot_cons add column if not exists spec text;
alter table public.nexloot_cons add column if not exists at bigint;
alter table public.nexloot_cons add column if not exists by_name text;
alter table public.nexloot_cons add column if not exists slots jsonb;
alter table public.nexloot_cons add column if not exists updated_at timestamp with time zone default now() not null;
alter table public.nexloot_cons enable row level security;
create table if not exists public.nexloot_cons_fights (
  guild text not null,
  t bigint not null,
  e integer default 0 not null,
  name text not null,
  boss text,
  ok boolean default false not null,
  d integer,
  inst text,
  prof text,
  miss jsonb default '[]'::jsonb not null,
  ran jsonb default '{}'::jsonb not null,
  ap boolean default false not null,
  up_by text,
  up_at timestamp with time zone default now() not null,
  korr text[],
  pk text,
  constraint nexloot_cons_fights_pkey PRIMARY KEY (guild, t, e, name)
);
alter table public.nexloot_cons_fights add column if not exists guild text;
alter table public.nexloot_cons_fights add column if not exists t bigint;
alter table public.nexloot_cons_fights add column if not exists e integer default 0 not null;
alter table public.nexloot_cons_fights add column if not exists name text;
alter table public.nexloot_cons_fights add column if not exists boss text;
alter table public.nexloot_cons_fights add column if not exists ok boolean default false not null;
alter table public.nexloot_cons_fights add column if not exists d integer;
alter table public.nexloot_cons_fights add column if not exists inst text;
alter table public.nexloot_cons_fights add column if not exists prof text;
alter table public.nexloot_cons_fights add column if not exists miss jsonb default '[]'::jsonb not null;
alter table public.nexloot_cons_fights add column if not exists ran jsonb default '{}'::jsonb not null;
alter table public.nexloot_cons_fights add column if not exists ap boolean default false not null;
alter table public.nexloot_cons_fights add column if not exists up_by text;
alter table public.nexloot_cons_fights add column if not exists up_at timestamp with time zone default now() not null;
alter table public.nexloot_cons_fights add column if not exists korr text[];
alter table public.nexloot_cons_fights add column if not exists pk text;
create index if not exists nexloot_cons_fights_gt ON public.nexloot_cons_fights USING btree (guild, t);
alter table public.nexloot_cons_fights enable row level security;
create table if not exists public.nexloot_cons_skip (
  guild text not null,
  t bigint not null,
  e integer default 0 not null,
  set_by text,
  at timestamp with time zone default now() not null,
  constraint nexloot_cons_skip_pkey PRIMARY KEY (guild, t, e)
);
alter table public.nexloot_cons_skip add column if not exists guild text;
alter table public.nexloot_cons_skip add column if not exists t bigint;
alter table public.nexloot_cons_skip add column if not exists e integer default 0 not null;
alter table public.nexloot_cons_skip add column if not exists set_by text;
alter table public.nexloot_cons_skip add column if not exists at timestamp with time zone default now() not null;
alter table public.nexloot_cons_skip enable row level security;
create table if not exists public.nexloot_gear (
  guild text not null,
  name text not null,
  at bigint not null,
  seen bigint default 0 not null,
  h text default ''::text not null,
  items text default ''::text not null,
  up_by text,
  up_at bigint default (EXTRACT(epoch FROM now()))::bigint not null,
  constraint nexloot_gear_pkey PRIMARY KEY (guild, name)
);
alter table public.nexloot_gear add column if not exists guild text;
alter table public.nexloot_gear add column if not exists name text;
alter table public.nexloot_gear add column if not exists at bigint;
alter table public.nexloot_gear add column if not exists seen bigint default 0 not null;
alter table public.nexloot_gear add column if not exists h text default ''::text not null;
alter table public.nexloot_gear add column if not exists items text default ''::text not null;
alter table public.nexloot_gear add column if not exists up_by text;
alter table public.nexloot_gear add column if not exists up_at bigint default (EXTRACT(epoch FROM now()))::bigint not null;
alter table public.nexloot_gear enable row level security;
create table if not exists public.nexloot_gear_names (
  guild text not null,
  id text not null,
  lang text not null,
  name text not null,
  constraint nexloot_gear_names_pkey PRIMARY KEY (guild, id, lang)
);
alter table public.nexloot_gear_names add column if not exists guild text;
alter table public.nexloot_gear_names add column if not exists id text;
alter table public.nexloot_gear_names add column if not exists lang text;
alter table public.nexloot_gear_names add column if not exists name text;
alter table public.nexloot_gear_names enable row level security;
create table if not exists public.nexloot_keys (
  id bigint default nextval('nexloot_keys_id_seq'::regclass) not null,
  guild text not null,
  name text not null,
  discord_id text,
  key_hash text not null,
  hint text,
  created_at timestamp with time zone default now() not null,
  created_by text,
  used_at timestamp with time zone,
  revoked_at timestamp with time zone,
  revoked_by text,
  constraint nexloot_keys_key_hash_key UNIQUE (key_hash),
  constraint nexloot_keys_pkey PRIMARY KEY (id)
);
alter table public.nexloot_keys add column if not exists id bigint default nextval('nexloot_keys_id_seq'::regclass) not null;
alter table public.nexloot_keys add column if not exists guild text;
alter table public.nexloot_keys add column if not exists name text;
alter table public.nexloot_keys add column if not exists discord_id text;
alter table public.nexloot_keys add column if not exists key_hash text;
alter table public.nexloot_keys add column if not exists hint text;
alter table public.nexloot_keys add column if not exists created_at timestamp with time zone default now() not null;
alter table public.nexloot_keys add column if not exists created_by text;
alter table public.nexloot_keys add column if not exists used_at timestamp with time zone;
alter table public.nexloot_keys add column if not exists revoked_at timestamp with time zone;
alter table public.nexloot_keys add column if not exists revoked_by text;
create index if not exists nexloot_keys_guild_idx ON public.nexloot_keys USING btree (guild);
alter table public.nexloot_keys enable row level security;
create table if not exists public.nexloot_links (
  guild text not null,
  char_name text not null,
  discord_id text not null,
  fav boolean default false not null,
  set_by text,
  at timestamp with time zone default now() not null,
  ok boolean default false not null,
  ok_by text,
  ok_at timestamp with time zone,
  code text,
  code_at timestamp with time zone,
  constraint nexloot_links_pkey PRIMARY KEY (guild, char_name)
);
alter table public.nexloot_links add column if not exists guild text;
alter table public.nexloot_links add column if not exists char_name text;
alter table public.nexloot_links add column if not exists discord_id text;
alter table public.nexloot_links add column if not exists fav boolean default false not null;
alter table public.nexloot_links add column if not exists set_by text;
alter table public.nexloot_links add column if not exists at timestamp with time zone default now() not null;
alter table public.nexloot_links add column if not exists ok boolean default false not null;
alter table public.nexloot_links add column if not exists ok_by text;
alter table public.nexloot_links add column if not exists ok_at timestamp with time zone;
alter table public.nexloot_links add column if not exists code text;
alter table public.nexloot_links add column if not exists code_at timestamp with time zone;
create index if not exists nexloot_links_discord_idx ON public.nexloot_links USING btree (guild, discord_id);
alter table public.nexloot_links enable row level security;
create table if not exists public.nexloot_members (
  guild text not null,
  name text not null,
  level integer default 0 not null,
  class text,
  rank text,
  rank_index integer,
  online boolean default false not null,
  last_seen bigint,
  role text,
  talents text,
  spec text,
  profs jsonb,
  info_at bigint,
  in_guild boolean default true not null,
  first_seen bigint not null,
  seen_at bigint not null,
  constraint nexloot_members_pkey PRIMARY KEY (guild, name)
);
alter table public.nexloot_members add column if not exists guild text;
alter table public.nexloot_members add column if not exists name text;
alter table public.nexloot_members add column if not exists level integer default 0 not null;
alter table public.nexloot_members add column if not exists class text;
alter table public.nexloot_members add column if not exists rank text;
alter table public.nexloot_members add column if not exists rank_index integer;
alter table public.nexloot_members add column if not exists online boolean default false not null;
alter table public.nexloot_members add column if not exists last_seen bigint;
alter table public.nexloot_members add column if not exists role text;
alter table public.nexloot_members add column if not exists talents text;
alter table public.nexloot_members add column if not exists spec text;
alter table public.nexloot_members add column if not exists profs jsonb;
alter table public.nexloot_members add column if not exists info_at bigint;
alter table public.nexloot_members add column if not exists in_guild boolean default true not null;
alter table public.nexloot_members add column if not exists first_seen bigint;
alter table public.nexloot_members add column if not exists seen_at bigint;
alter table public.nexloot_members enable row level security;
create table if not exists public.nexloot_milestones (
  id bigint default nextval('nexloot_milestones_id_seq'::regclass) not null,
  guild text not null,
  name text not null,
  kind text not null,
  value integer not null,
  place integer,
  class text,
  at bigint not null,
  created bigint default (EXTRACT(epoch FROM now()))::bigint not null,
  posted_at bigint,
  posted_by text,
  constraint nexloot_milestones_guild_name_kind_value_key UNIQUE (guild, name, kind, value),
  constraint nexloot_milestones_pkey PRIMARY KEY (id)
);
alter table public.nexloot_milestones add column if not exists id bigint default nextval('nexloot_milestones_id_seq'::regclass) not null;
alter table public.nexloot_milestones add column if not exists guild text;
alter table public.nexloot_milestones add column if not exists name text;
alter table public.nexloot_milestones add column if not exists kind text;
alter table public.nexloot_milestones add column if not exists value integer;
alter table public.nexloot_milestones add column if not exists place integer;
alter table public.nexloot_milestones add column if not exists class text;
alter table public.nexloot_milestones add column if not exists at bigint;
alter table public.nexloot_milestones add column if not exists created bigint default (EXTRACT(epoch FROM now()))::bigint not null;
alter table public.nexloot_milestones add column if not exists posted_at bigint;
alter table public.nexloot_milestones add column if not exists posted_by text;
create index if not exists nexloot_milestones_guild_idx ON public.nexloot_milestones USING btree (guild, at DESC);
alter table public.nexloot_milestones enable row level security;
create table if not exists public.nexloot_notify_cfg (
  id integer default 1 not null,
  url text not null,
  pub text not null,
  site text,
  constraint nexloot_notify_cfg_pkey PRIMARY KEY (id),
  constraint nexloot_notify_cfg_id_check CHECK ((id = 1))
);
alter table public.nexloot_notify_cfg add column if not exists id integer default 1 not null;
alter table public.nexloot_notify_cfg add column if not exists url text;
alter table public.nexloot_notify_cfg add column if not exists pub text;
alter table public.nexloot_notify_cfg add column if not exists site text;
alter table public.nexloot_notify_cfg enable row level security;
create table if not exists public.nexloot_notify_dev (
  id bigint generated always as identity not null,
  guild text not null,
  discord_id text not null,
  endpoint text not null,
  p256dh text not null,
  auth text not null,
  device text,
  lang text default 'de'::text not null,
  tz text default 'Europe/Berlin'::text not null,
  site text not null,
  opt jsonb default '{}'::jsonb not null,
  created_at timestamp with time zone default now() not null,
  seen_at timestamp with time zone default now() not null,
  ok_at timestamp with time zone,
  test_at timestamp with time zone,
  fails integer default 0 not null,
  constraint nexloot_notify_dev_endpoint_key UNIQUE (endpoint),
  constraint nexloot_notify_dev_pkey PRIMARY KEY (id)
);
alter table public.nexloot_notify_dev add column if not exists id bigint generated always as identity not null;
alter table public.nexloot_notify_dev add column if not exists guild text;
alter table public.nexloot_notify_dev add column if not exists discord_id text;
alter table public.nexloot_notify_dev add column if not exists endpoint text;
alter table public.nexloot_notify_dev add column if not exists p256dh text;
alter table public.nexloot_notify_dev add column if not exists auth text;
alter table public.nexloot_notify_dev add column if not exists device text;
alter table public.nexloot_notify_dev add column if not exists lang text default 'de'::text not null;
alter table public.nexloot_notify_dev add column if not exists tz text default 'Europe/Berlin'::text not null;
alter table public.nexloot_notify_dev add column if not exists site text;
alter table public.nexloot_notify_dev add column if not exists opt jsonb default '{}'::jsonb not null;
alter table public.nexloot_notify_dev add column if not exists created_at timestamp with time zone default now() not null;
alter table public.nexloot_notify_dev add column if not exists seen_at timestamp with time zone default now() not null;
alter table public.nexloot_notify_dev add column if not exists ok_at timestamp with time zone;
alter table public.nexloot_notify_dev add column if not exists test_at timestamp with time zone;
alter table public.nexloot_notify_dev add column if not exists fails integer default 0 not null;
create index if not exists nexloot_notify_dev_who ON public.nexloot_notify_dev USING btree (guild, discord_id);
alter table public.nexloot_notify_dev enable row level security;
create table if not exists public.nexloot_notify_out (
  id bigint generated always as identity not null,
  dev_id bigint not null,
  kind text not null,
  title text not null,
  body text not null,
  url text default ''::text not null,
  tag text,
  created_at timestamp with time zone default now() not null,
  until timestamp with time zone not null,
  next_at timestamp with time zone default now() not null,
  tries integer default 0 not null,
  sent_at timestamp with time zone,
  status integer,
  constraint nexloot_notify_out_pkey PRIMARY KEY (id)
);
alter table public.nexloot_notify_out add column if not exists id bigint generated always as identity not null;
alter table public.nexloot_notify_out add column if not exists dev_id bigint;
alter table public.nexloot_notify_out add column if not exists kind text;
alter table public.nexloot_notify_out add column if not exists title text;
alter table public.nexloot_notify_out add column if not exists body text;
alter table public.nexloot_notify_out add column if not exists url text default ''::text not null;
alter table public.nexloot_notify_out add column if not exists tag text;
alter table public.nexloot_notify_out add column if not exists created_at timestamp with time zone default now() not null;
alter table public.nexloot_notify_out add column if not exists until timestamp with time zone;
alter table public.nexloot_notify_out add column if not exists next_at timestamp with time zone default now() not null;
alter table public.nexloot_notify_out add column if not exists tries integer default 0 not null;
alter table public.nexloot_notify_out add column if not exists sent_at timestamp with time zone;
alter table public.nexloot_notify_out add column if not exists status integer;
create index if not exists nexloot_notify_out_dev ON public.nexloot_notify_out USING btree (dev_id);
create index if not exists nexloot_notify_out_offen ON public.nexloot_notify_out USING btree (next_at) WHERE (sent_at IS NULL);
alter table public.nexloot_notify_out enable row level security;
create table if not exists public.nexloot_notify_setup (
  setup_id bigint not null,
  guild text not null,
  rev integer,
  places jsonb,
  starts_at bigint,
  remind_for bigint,
  constraint nexloot_notify_setup_pkey PRIMARY KEY (setup_id)
);
alter table public.nexloot_notify_setup add column if not exists setup_id bigint;
alter table public.nexloot_notify_setup add column if not exists guild text;
alter table public.nexloot_notify_setup add column if not exists rev integer;
alter table public.nexloot_notify_setup add column if not exists places jsonb;
alter table public.nexloot_notify_setup add column if not exists starts_at bigint;
alter table public.nexloot_notify_setup add column if not exists remind_for bigint;
alter table public.nexloot_notify_setup enable row level security;
create table if not exists public.nexloot_prio (
  guild text not null,
  char_name text not null,
  at bigint default 0 not null,
  by_name text,
  l integer[] default '{}'::integer[] not null,
  h integer[] default '{}'::integer[] not null,
  updated_at timestamp with time zone default now() not null,
  n jsonb default '{}'::jsonb not null,
  constraint nexloot_prio_pkey PRIMARY KEY (guild, char_name)
);
alter table public.nexloot_prio add column if not exists guild text;
alter table public.nexloot_prio add column if not exists char_name text;
alter table public.nexloot_prio add column if not exists at bigint default 0 not null;
alter table public.nexloot_prio add column if not exists by_name text;
alter table public.nexloot_prio add column if not exists l integer[] default '{}'::integer[] not null;
alter table public.nexloot_prio add column if not exists h integer[] default '{}'::integer[] not null;
alter table public.nexloot_prio add column if not exists updated_at timestamp with time zone default now() not null;
alter table public.nexloot_prio add column if not exists n jsonb default '{}'::jsonb not null;
alter table public.nexloot_prio enable row level security;
create table if not exists public.nexloot_recipe_names (
  guild text not null,
  id text not null,
  lang text not null,
  name text not null,
  constraint nexloot_recipe_names_pkey PRIMARY KEY (guild, id, lang)
);
alter table public.nexloot_recipe_names add column if not exists guild text;
alter table public.nexloot_recipe_names add column if not exists id text;
alter table public.nexloot_recipe_names add column if not exists lang text;
alter table public.nexloot_recipe_names add column if not exists name text;
alter table public.nexloot_recipe_names enable row level security;
create table if not exists public.nexloot_recipes (
  guild text not null,
  name text not null,
  prof text not null,
  skill integer,
  at bigint not null,
  h text default ''::text not null,
  ids text default ''::text not null,
  up_by text,
  up_at bigint default (EXTRACT(epoch FROM now()))::bigint not null,
  constraint nexloot_recipes_pkey PRIMARY KEY (guild, name, prof)
);
alter table public.nexloot_recipes add column if not exists guild text;
alter table public.nexloot_recipes add column if not exists name text;
alter table public.nexloot_recipes add column if not exists prof text;
alter table public.nexloot_recipes add column if not exists skill integer;
alter table public.nexloot_recipes add column if not exists at bigint;
alter table public.nexloot_recipes add column if not exists h text default ''::text not null;
alter table public.nexloot_recipes add column if not exists ids text default ''::text not null;
alter table public.nexloot_recipes add column if not exists up_by text;
alter table public.nexloot_recipes add column if not exists up_at bigint default (EXTRACT(epoch FROM now()))::bigint not null;
alter table public.nexloot_recipes enable row level security;
create table if not exists public.nexloot_rh_cache (
  guild text not null,
  event_id text not null,
  data jsonb not null,
  at timestamp with time zone default now() not null,
  constraint nexloot_rh_cache_pkey PRIMARY KEY (guild, event_id)
);
alter table public.nexloot_rh_cache add column if not exists guild text;
alter table public.nexloot_rh_cache add column if not exists event_id text;
alter table public.nexloot_rh_cache add column if not exists data jsonb;
alter table public.nexloot_rh_cache add column if not exists at timestamp with time zone default now() not null;
alter table public.nexloot_rh_cache enable row level security;
create table if not exists public.nexloot_secret (
  guild text not null,
  pw_hash text not null,
  shared_off boolean default false not null,
  constraint nexloot_secret_pkey PRIMARY KEY (guild)
);
alter table public.nexloot_secret add column if not exists guild text;
alter table public.nexloot_secret add column if not exists pw_hash text;
alter table public.nexloot_secret add column if not exists shared_off boolean default false not null;
alter table public.nexloot_secret enable row level security;
create table if not exists public.nexloot_settings (
  guild text not null,
  key text not null,
  value jsonb default '{}'::jsonb not null,
  updated_by text,
  updated_at timestamp with time zone default now() not null,
  constraint nexloot_settings_pkey PRIMARY KEY (guild, key)
);
alter table public.nexloot_settings add column if not exists guild text;
alter table public.nexloot_settings add column if not exists key text;
alter table public.nexloot_settings add column if not exists value jsonb default '{}'::jsonb not null;
alter table public.nexloot_settings add column if not exists updated_by text;
alter table public.nexloot_settings add column if not exists updated_at timestamp with time zone default now() not null;
alter table public.nexloot_settings enable row level security;
create table if not exists public.nexloot_setups (
  id bigint default nextval('nexloot_setups_id_seq'::regclass) not null,
  guild text not null,
  title text not null,
  size integer default 40 not null,
  starts_at bigint,
  status text default 'draft'::text not null,
  data jsonb default '{}'::jsonb not null,
  rh_event text,
  rev integer default 1 not null,
  created_by text,
  updated_by text,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  dc_msg text,
  dc_hook text,
  dc_rev integer,
  dc_at bigint,
  dc_by text,
  dc_claim bigint,
  sess text,
  rh_sent_at bigint,
  rh_sent_rev integer,
  rh_sent_by text,
  rh_ann text,
  constraint nexloot_setups_pkey PRIMARY KEY (id)
);
alter table public.nexloot_setups add column if not exists id bigint default nextval('nexloot_setups_id_seq'::regclass) not null;
alter table public.nexloot_setups add column if not exists guild text;
alter table public.nexloot_setups add column if not exists title text;
alter table public.nexloot_setups add column if not exists size integer default 40 not null;
alter table public.nexloot_setups add column if not exists starts_at bigint;
alter table public.nexloot_setups add column if not exists status text default 'draft'::text not null;
alter table public.nexloot_setups add column if not exists data jsonb default '{}'::jsonb not null;
alter table public.nexloot_setups add column if not exists rh_event text;
alter table public.nexloot_setups add column if not exists rev integer default 1 not null;
alter table public.nexloot_setups add column if not exists created_by text;
alter table public.nexloot_setups add column if not exists updated_by text;
alter table public.nexloot_setups add column if not exists created_at timestamp with time zone default now() not null;
alter table public.nexloot_setups add column if not exists updated_at timestamp with time zone default now() not null;
alter table public.nexloot_setups add column if not exists dc_msg text;
alter table public.nexloot_setups add column if not exists dc_hook text;
alter table public.nexloot_setups add column if not exists dc_rev integer;
alter table public.nexloot_setups add column if not exists dc_at bigint;
alter table public.nexloot_setups add column if not exists dc_by text;
alter table public.nexloot_setups add column if not exists dc_claim bigint;
alter table public.nexloot_setups add column if not exists sess text;
alter table public.nexloot_setups add column if not exists rh_sent_at bigint;
alter table public.nexloot_setups add column if not exists rh_sent_rev integer;
alter table public.nexloot_setups add column if not exists rh_sent_by text;
alter table public.nexloot_setups add column if not exists rh_ann text;
create index if not exists nexloot_setups_guild_idx ON public.nexloot_setups USING btree (guild, starts_at);
alter table public.nexloot_setups enable row level security;
create table if not exists public.nexloot_snapshots (
  id bigint default nextval('nexloot_snapshots_id_seq'::regclass) not null,
  guild text not null,
  rev bigint not null,
  data jsonb not null,
  created_at timestamp with time zone default now() not null,
  created_by text,
  constraint nexloot_snapshots_pkey PRIMARY KEY (id)
);
alter table public.nexloot_snapshots add column if not exists id bigint default nextval('nexloot_snapshots_id_seq'::regclass) not null;
alter table public.nexloot_snapshots add column if not exists guild text;
alter table public.nexloot_snapshots add column if not exists rev bigint;
alter table public.nexloot_snapshots add column if not exists data jsonb;
alter table public.nexloot_snapshots add column if not exists created_at timestamp with time zone default now() not null;
alter table public.nexloot_snapshots add column if not exists created_by text;
create index if not exists nexloot_snapshots_guild_idx ON public.nexloot_snapshots USING btree (guild, id DESC);
alter table public.nexloot_snapshots enable row level security;
create table if not exists public.nexloot_state (
  guild text not null,
  rev bigint default 0 not null,
  data jsonb default '{}'::jsonb not null,
  updated_at timestamp with time zone default now() not null,
  updated_by text,
  constraint nexloot_state_pkey PRIMARY KEY (guild)
);
alter table public.nexloot_state add column if not exists guild text;
alter table public.nexloot_state add column if not exists rev bigint default 0 not null;
alter table public.nexloot_state add column if not exists data jsonb default '{}'::jsonb not null;
alter table public.nexloot_state add column if not exists updated_at timestamp with time zone default now() not null;
alter table public.nexloot_state add column if not exists updated_by text;
alter table public.nexloot_state enable row level security;
create table if not exists public.nexloot_users (
  guild text not null,
  discord_id text not null,
  uid uuid,
  name text,
  avatar text,
  role text default 'member'::text not null,
  unlocked_at timestamp with time zone,
  created_at timestamp with time zone default now() not null,
  seen_at timestamp with time zone,
  constraint nexloot_users_pkey PRIMARY KEY (guild, discord_id)
);
alter table public.nexloot_users add column if not exists guild text;
alter table public.nexloot_users add column if not exists discord_id text;
alter table public.nexloot_users add column if not exists uid uuid;
alter table public.nexloot_users add column if not exists name text;
alter table public.nexloot_users add column if not exists avatar text;
alter table public.nexloot_users add column if not exists role text default 'member'::text not null;
alter table public.nexloot_users add column if not exists unlocked_at timestamp with time zone;
alter table public.nexloot_users add column if not exists created_at timestamp with time zone default now() not null;
alter table public.nexloot_users add column if not exists seen_at timestamp with time zone;
alter table public.nexloot_users enable row level security;
create table if not exists public.nexloot_votes (
  guild text not null,
  host text not null,
  sid bigint not null,
  items jsonb default '[]'::jsonb not null,
  updated_at timestamp with time zone default now() not null,
  constraint nexloot_votes_pkey PRIMARY KEY (guild, host, sid)
);
alter table public.nexloot_votes add column if not exists guild text;
alter table public.nexloot_votes add column if not exists host text;
alter table public.nexloot_votes add column if not exists sid bigint;
alter table public.nexloot_votes add column if not exists items jsonb default '[]'::jsonb not null;
alter table public.nexloot_votes add column if not exists updated_at timestamp with time zone default now() not null;
alter table public.nexloot_votes enable row level security;
create table if not exists public.nexloot_wcl_chars (
  guild text not null,
  key text not null,
  name text not null,
  server text not null,
  region text not null,
  found boolean default false not null,
  metric text,
  best numeric,
  median numeric,
  zone_id integer,
  bosses integer,
  ranks jsonb,
  err text,
  at timestamp with time zone default now() not null,
  alt_metric text,
  alt_best numeric,
  diag jsonb,
  constraint nexloot_wcl_chars_pkey PRIMARY KEY (guild, key)
);
alter table public.nexloot_wcl_chars add column if not exists guild text;
alter table public.nexloot_wcl_chars add column if not exists key text;
alter table public.nexloot_wcl_chars add column if not exists name text;
alter table public.nexloot_wcl_chars add column if not exists server text;
alter table public.nexloot_wcl_chars add column if not exists region text;
alter table public.nexloot_wcl_chars add column if not exists found boolean default false not null;
alter table public.nexloot_wcl_chars add column if not exists metric text;
alter table public.nexloot_wcl_chars add column if not exists best numeric;
alter table public.nexloot_wcl_chars add column if not exists median numeric;
alter table public.nexloot_wcl_chars add column if not exists zone_id integer;
alter table public.nexloot_wcl_chars add column if not exists bosses integer;
alter table public.nexloot_wcl_chars add column if not exists ranks jsonb;
alter table public.nexloot_wcl_chars add column if not exists err text;
alter table public.nexloot_wcl_chars add column if not exists at timestamp with time zone default now() not null;
alter table public.nexloot_wcl_chars add column if not exists alt_metric text;
alter table public.nexloot_wcl_chars add column if not exists alt_best numeric;
alter table public.nexloot_wcl_chars add column if not exists diag jsonb;
alter table public.nexloot_wcl_chars enable row level security;
create table if not exists public.nexloot_wcl_pull (
  guild text not null,
  code text not null,
  fight integer not null,
  name text not null,
  a integer[] default '{}'::integer[] not null,
  w integer,
  o integer,
  mi integer,
  oi integer,
  at timestamp with time zone default now() not null,
  constraint nexloot_wcl_pull_pkey PRIMARY KEY (guild, code, fight, name)
);
alter table public.nexloot_wcl_pull add column if not exists guild text;
alter table public.nexloot_wcl_pull add column if not exists code text;
alter table public.nexloot_wcl_pull add column if not exists fight integer;
alter table public.nexloot_wcl_pull add column if not exists name text;
alter table public.nexloot_wcl_pull add column if not exists a integer[] default '{}'::integer[] not null;
alter table public.nexloot_wcl_pull add column if not exists w integer;
alter table public.nexloot_wcl_pull add column if not exists o integer;
alter table public.nexloot_wcl_pull add column if not exists mi integer;
alter table public.nexloot_wcl_pull add column if not exists oi integer;
alter table public.nexloot_wcl_pull add column if not exists at timestamp with time zone default now() not null;
alter table public.nexloot_wcl_pull enable row level security;
create table if not exists public.nexloot_wcl_pullf (
  guild text not null,
  code text not null,
  fight integer not null,
  t bigint,
  n integer default 0 not null,
  tries integer default 0 not null,
  at timestamp with time zone default now() not null,
  constraint nexloot_wcl_pullf_pkey PRIMARY KEY (guild, code, fight)
);
alter table public.nexloot_wcl_pullf add column if not exists guild text;
alter table public.nexloot_wcl_pullf add column if not exists code text;
alter table public.nexloot_wcl_pullf add column if not exists fight integer;
alter table public.nexloot_wcl_pullf add column if not exists t bigint;
alter table public.nexloot_wcl_pullf add column if not exists n integer default 0 not null;
alter table public.nexloot_wcl_pullf add column if not exists tries integer default 0 not null;
alter table public.nexloot_wcl_pullf add column if not exists at timestamp with time zone default now() not null;
create index if not exists nexloot_wcl_pullf_t ON public.nexloot_wcl_pullf USING btree (guild, t);
alter table public.nexloot_wcl_pullf enable row level security;
create table if not exists public.nexloot_wcl_reports (
  guild text not null,
  code text not null,
  title text,
  start_ms bigint not null,
  end_ms bigint,
  zone_id integer,
  zone text,
  owner text,
  fights jsonb,
  players jsonb,
  full_run boolean default false not null,
  need boolean default true not null,
  tries integer default 0 not null,
  at timestamp with time zone default now() not null,
  hidden boolean default false not null,
  manual boolean default false not null,
  edit_by text,
  edit_at timestamp with time zone,
  constraint nexloot_wcl_reports_pkey PRIMARY KEY (guild, code)
);
alter table public.nexloot_wcl_reports add column if not exists guild text;
alter table public.nexloot_wcl_reports add column if not exists code text;
alter table public.nexloot_wcl_reports add column if not exists title text;
alter table public.nexloot_wcl_reports add column if not exists start_ms bigint;
alter table public.nexloot_wcl_reports add column if not exists end_ms bigint;
alter table public.nexloot_wcl_reports add column if not exists zone_id integer;
alter table public.nexloot_wcl_reports add column if not exists zone text;
alter table public.nexloot_wcl_reports add column if not exists owner text;
alter table public.nexloot_wcl_reports add column if not exists fights jsonb;
alter table public.nexloot_wcl_reports add column if not exists players jsonb;
alter table public.nexloot_wcl_reports add column if not exists full_run boolean default false not null;
alter table public.nexloot_wcl_reports add column if not exists need boolean default true not null;
alter table public.nexloot_wcl_reports add column if not exists tries integer default 0 not null;
alter table public.nexloot_wcl_reports add column if not exists at timestamp with time zone default now() not null;
alter table public.nexloot_wcl_reports add column if not exists hidden boolean default false not null;
alter table public.nexloot_wcl_reports add column if not exists manual boolean default false not null;
alter table public.nexloot_wcl_reports add column if not exists edit_by text;
alter table public.nexloot_wcl_reports add column if not exists edit_at timestamp with time zone;
create index if not exists nexloot_wcl_reports_start ON public.nexloot_wcl_reports USING btree (guild, start_ms DESC);
alter table public.nexloot_wcl_reports enable row level security;
create table if not exists public.nexloot_wcl_speed (
  guild text not null,
  k text not null,
  v jsonb default '{}'::jsonb not null,
  bd integer,
  at timestamp with time zone,
  next_at timestamp with time zone default now() not null,
  tries integer default 0 not null,
  constraint nexloot_wcl_speed_pkey PRIMARY KEY (guild, k)
);
alter table public.nexloot_wcl_speed add column if not exists guild text;
alter table public.nexloot_wcl_speed add column if not exists k text;
alter table public.nexloot_wcl_speed add column if not exists v jsonb default '{}'::jsonb not null;
alter table public.nexloot_wcl_speed add column if not exists bd integer;
alter table public.nexloot_wcl_speed add column if not exists at timestamp with time zone;
alter table public.nexloot_wcl_speed add column if not exists next_at timestamp with time zone default now() not null;
alter table public.nexloot_wcl_speed add column if not exists tries integer default 0 not null;
alter table public.nexloot_wcl_speed enable row level security;
create table if not exists public.nexloot_wcl_state (
  guild text not null,
  src text,
  list_at timestamp with time zone,
  full_at timestamp with time zone,
  err text,
  err_at timestamp with time zone,
  points jsonb,
  updated_at timestamp with time zone default now() not null,
  blocked_until timestamp with time zone,
  bplan jsonb,
  aplan jsonb,
  app_seen_at timestamp with time zone,
  app_ok_at timestamp with time zone,
  app_by text,
  app_id text,
  want_at timestamp with time zone,
  pull_err text,
  pull_err_at timestamp with time zone,
  constraint nexloot_wcl_state_pkey PRIMARY KEY (guild)
);
alter table public.nexloot_wcl_state add column if not exists guild text;
alter table public.nexloot_wcl_state add column if not exists src text;
alter table public.nexloot_wcl_state add column if not exists list_at timestamp with time zone;
alter table public.nexloot_wcl_state add column if not exists full_at timestamp with time zone;
alter table public.nexloot_wcl_state add column if not exists err text;
alter table public.nexloot_wcl_state add column if not exists err_at timestamp with time zone;
alter table public.nexloot_wcl_state add column if not exists points jsonb;
alter table public.nexloot_wcl_state add column if not exists updated_at timestamp with time zone default now() not null;
alter table public.nexloot_wcl_state add column if not exists blocked_until timestamp with time zone;
alter table public.nexloot_wcl_state add column if not exists bplan jsonb;
alter table public.nexloot_wcl_state add column if not exists aplan jsonb;
alter table public.nexloot_wcl_state add column if not exists app_seen_at timestamp with time zone;
alter table public.nexloot_wcl_state add column if not exists app_ok_at timestamp with time zone;
alter table public.nexloot_wcl_state add column if not exists app_by text;
alter table public.nexloot_wcl_state add column if not exists app_id text;
alter table public.nexloot_wcl_state add column if not exists want_at timestamp with time zone;
alter table public.nexloot_wcl_state add column if not exists pull_err text;
alter table public.nexloot_wcl_state add column if not exists pull_err_at timestamp with time zone;
alter table public.nexloot_wcl_state enable row level security;
create table if not exists public.nexloot_wcl_token (
  id integer default 1 not null,
  cid text not null,
  token text not null,
  until timestamp with time zone not null,
  host text,
  at timestamp with time zone default now(),
  api text,
  constraint nexloot_wcl_token_pkey PRIMARY KEY (id),
  constraint nexloot_wcl_token_id_check CHECK ((id = 1))
);
alter table public.nexloot_wcl_token add column if not exists id integer default 1 not null;
alter table public.nexloot_wcl_token add column if not exists cid text;
alter table public.nexloot_wcl_token add column if not exists token text;
alter table public.nexloot_wcl_token add column if not exists until timestamp with time zone;
alter table public.nexloot_wcl_token add column if not exists host text;
alter table public.nexloot_wcl_token add column if not exists at timestamp with time zone default now();
alter table public.nexloot_wcl_token add column if not exists api text;
alter table public.nexloot_wcl_token enable row level security;
do $$ begin if not exists (select 1 from pg_constraint where conname = 'nexloot_notify_out_dev_id_fkey') then alter table public.nexloot_notify_out add constraint nexloot_notify_out_dev_id_fkey FOREIGN KEY (dev_id) REFERENCES nexloot_notify_dev(id) ON DELETE CASCADE; end if; end $$;
do $$ begin if not exists (select 1 from pg_constraint where conname = 'nexloot_notify_setup_setup_id_fkey') then alter table public.nexloot_notify_setup add constraint nexloot_notify_setup_setup_id_fkey FOREIGN KEY (setup_id) REFERENCES nexloot_setups(id) ON DELETE CASCADE; end if; end $$;

-- ---- Funktionen 1/4
set check_function_bodies = off;
set client_min_messages = warning;
CREATE OR REPLACE FUNCTION public.nexloot_access(p_guild text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  perform public.nexloot_need_officer(p_guild);
  return jsonb_build_object(
    'members_only', public.nexloot_members_only(p_guild),
    'public_guild', public.nexloot_public_guild(p_guild),
    'shared_off', coalesce((select s.shared_off from public.nexloot_secret s where s.guild = p_guild), false),
    'keys', coalesce((select jsonb_agg(jsonb_build_object('id', k.id, 'name', k.name, 'discord_id', k.discord_id,
                        'discord_name', (select u.name from public.nexloot_users u where u.guild = k.guild and u.discord_id = k.discord_id),
                        'hint', k.hint, 'created_at', k.created_at, 'created_by', k.created_by, 'used_at', k.used_at,
                        'revoked_at', k.revoked_at, 'revoked_by', k.revoked_by) order by k.revoked_at is not null, lower(k.name), k.id)
                      from public.nexloot_keys k where k.guild = p_guild), '[]'::jsonb),
    'apps', coalesce((select jsonb_agg(jsonb_build_object('app_id', a.app_id, 'name', a.name, 'key_id', a.key_id,
                        'key_name', (select k.name from public.nexloot_keys k where k.id = a.key_id),
                        'key_revoked', (select k.revoked_at is not null from public.nexloot_keys k where k.id = a.key_id),
                        'version', a.version, 'info', a.info, 'synced_at', a.synced_at, 'seen_at', a.seen_at)
                        order by a.seen_at desc)
                      from public.nexloot_apps a where a.guild = p_guild), '[]'::jsonb),
    'latest', (select a.version from public.nexloot_apps a
                where a.guild = p_guild and a.seen_at > now() - interval '60 days' and a.version ~ '^\d{1,5}(\.\d{1,5}){0,3}$'
                order by public.nexloot_ver(a.version) desc limit 1),
    -- Companion-Apps vor 1.15 melden sich nicht; sie stehen aber als Absender in den letzten Ständen
    'old_apps', coalesce((select jsonb_agg(jsonb_build_object('name', x.who, 'at', x.at) order by x.at desc)
                    from (select sn.created_by as who, max(sn.created_at) as at from public.nexloot_snapshots sn
                           where sn.guild = p_guild and sn.created_at > now() - interval '30 days'
                             and coalesce(sn.created_by, '') <> '' and sn.created_by !~ '[()]' and sn.created_by <> 'Neustart'
                           group by sn.created_by) x
                   where not exists (select 1 from public.nexloot_apps a where a.guild = p_guild and lower(a.name) = lower(x.who)
                                       and public.nexloot_ver(a.version) >= '{1,15}'::int[])), '[]'::jsonb),
    'pending', (select count(*) from public.nexloot_links l where l.guild = p_guild and not l.ok),
    'guard', public.nexloot_guard_status());
end $function$;
revoke all on function public.nexloot_access(p_guild text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_access(p_guild text) to authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_access_public(p_guild text, p_public_guild boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare me public.nexloot_users;
begin
  me := public.nexloot_need_officer(p_guild);
  if p_public_guild is null then raise exception 'NexLoot: an oder aus?'; end if;
  insert into public.nexloot_settings (guild, key, value, updated_by)
    values (p_guild, 'public_guild', to_jsonb(p_public_guild), left(coalesce(me.name, 'Offizier'), 64))
    on conflict (guild, key) do update set value = excluded.value, updated_by = excluded.updated_by, updated_at = now();
  return public.nexloot_access(p_guild);
end $function$;
revoke all on function public.nexloot_access_public(p_guild text, p_public_guild boolean) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_access_public(p_guild text, p_public_guild boolean) to authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_access_set(p_guild text, p_members_only boolean, p_shared_off boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare me public.nexloot_users;
begin
  me := public.nexloot_need_officer(p_guild);
  if p_shared_off is not null then
    if p_shared_off and not exists (select 1 from public.nexloot_keys where guild = p_guild and revoked_at is null) then
      raise exception 'NexLoot: Erst eigene Zugänge anlegen, dann das gemeinsame Passwort abschalten';
    end if;
    update public.nexloot_secret set shared_off = p_shared_off where guild = p_guild;
  end if;
  if p_members_only is not null then
    insert into public.nexloot_settings (guild, key, value, updated_by)
      values (p_guild, 'members_only', to_jsonb(p_members_only), left(coalesce(me.name, 'Offizier'), 64))
      on conflict (guild, key) do update set value = excluded.value, updated_by = excluded.updated_by, updated_at = now();
  end if;
  return public.nexloot_access(p_guild);
end $function$;
revoke all on function public.nexloot_access_set(p_guild text, p_members_only boolean, p_shared_off boolean) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_access_set(p_guild text, p_members_only boolean, p_shared_off boolean) to authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_admin(p_guild text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  -- nexloot-0.52
  perform public.nexloot_need_officer(p_guild);
  return jsonb_build_object(
    'users', coalesce((select jsonb_agg(jsonb_build_object('discord_id', x.discord_id, 'name', x.name, 'avatar', x.avatar, 'role', x.role,
                         'login', x.uid is not null, 'seen_at', x.seen_at, 'unlocked_at', x.unlocked_at) order by lower(coalesce(x.name, x.discord_id)))
                       from public.nexloot_users x where x.guild = p_guild), '[]'::jsonb),
    'links', coalesce((select jsonb_agg(jsonb_build_object('char', l.char_name, 'discord_id', l.discord_id, 'fav', l.fav, 'set_by', l.set_by, 'at', l.at,
                         'ok', l.ok, 'ok_by', l.ok_by, 'ok_at', l.ok_at, 'in_guild', coalesce(m.in_guild, false))
                         order by l.char_name)
                       from public.nexloot_links l
                       left join public.nexloot_members m on m.guild = l.guild and m.name = l.char_name
                      where l.guild = p_guild), '[]'::jsonb),
    'emojis', public.nexloot_dc_emojis_of(p_guild),
    'members_only', public.nexloot_members_only(p_guild));
end $function$;
revoke all on function public.nexloot_admin(p_guild text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_admin(p_guild text) to authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_app_code(p_guild text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  a constant text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789'; -- (ohne I, L, O, 0 und 1: leicht zu verwechseln)
  b bytea := extensions.gen_random_bytes(8);
  c text := '';
  i integer;
  bis timestamptz := now() + interval '30 minutes';
begin
  perform public.nexloot_touch(p_guild);
  for i in 0 .. 7 loop c := c || substr(a, get_byte(b, i) % 31 + 1, 1); end loop;
  delete from public.nexloot_app_codes where until < now();
  insert into public.nexloot_app_codes (uid, guild, code_hash, until) values (auth.uid(), p_guild, encode(extensions.digest(c, 'sha256'), 'hex'), bis)
    on conflict (uid) do update set guild = excluded.guild, code_hash = excluded.code_hash, until = excluded.until;
  return jsonb_build_object('code', substr(c, 1, 4) || '-' || substr(c, 5), 'until', extract(epoch from bis)::bigint);
end $function$;
revoke all on function public.nexloot_app_code(p_guild text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_app_code(p_guild text) to authenticated;
CREATE OR REPLACE FUNCTION public.nexloot_app_code_use(p_code text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  c text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g'));
  v uuid;
  m text;
begin
  delete from public.nexloot_app_tries where at < now() - interval '10 minutes';
  if (select count(*) from public.nexloot_app_tries) >= 40 then return jsonb_build_object('ok', false, 'wait', true); end if;
  delete from public.nexloot_app_codes where code_hash = encode(extensions.digest(c, 'sha256'), 'hex') and until > now() returning uid into v;
  if v is null then
    insert into public.nexloot_app_tries default values;
    return jsonb_build_object('ok', false);
  end if;
  select x.email into m from auth.users x where x.id = v;
  return jsonb_build_object('ok', m is not null, 'email', m);
end $function$;
revoke all on function public.nexloot_app_code_use(p_code text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_app_code_use(p_code text) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_app_enter(p_guild text, p_secret text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  perform public.nexloot_check(p_guild, p_secret);
  perform set_config('nexloot.app', p_guild, true);   -- gilt nur für diese Abfrage (Transaktion)
end $function$;
revoke all on function public.nexloot_app_enter(p_guild text, p_secret text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_app_enter(p_guild text, p_secret text) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_app_files(p_guild text, p_secret text, p_version text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  r public.nexloot_app_release;
begin
  perform public.nexloot_check(p_guild, p_secret);
  select * into r from public.nexloot_app_release where guild = p_guild;
  if not found or r.version <> coalesce(p_version, '') then return null; end if;
  return r.files;
end $function$;
revoke all on function public.nexloot_app_files(p_guild text, p_secret text, p_version text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_app_files(p_guild text, p_secret text, p_version text) to anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_app_forget(p_guild text, p_app_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  perform public.nexloot_need_officer(p_guild);
  delete from public.nexloot_apps where guild = p_guild and app_id = p_app_id;
  return public.nexloot_access(p_guild);
end $function$;
revoke all on function public.nexloot_app_forget(p_guild text, p_app_id text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_app_forget(p_guild text, p_app_id text) to authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_app_latest(p_guild text, p_secret text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  r public.nexloot_app_release;
begin
  perform public.nexloot_check(p_guild, p_secret);
  select * into r from public.nexloot_app_release where guild = p_guild;
  if not found then return null; end if;
  return jsonb_build_object('version', r.version, 'manifest', r.manifest, 'sig', r.sig, 'by', r.pub_by,
    'at', floor(extract(epoch from r.at))::bigint);
end $function$;
revoke all on function public.nexloot_app_latest(p_guild text, p_secret text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_app_latest(p_guild text, p_secret text) to anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_app_publish(p_guild text, p_secret text, p_version text, p_manifest text, p_sig text, p_files jsonb, p_by text DEFAULT NULL::text, p_force boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  cur text;
  k text;
begin
  perform public.nexloot_check(p_guild, p_secret);
  if public.nexloot_app_vparts(p_version) is null then raise exception 'NexLoot: ungültige Version'; end if;
  if coalesce(p_manifest, '') = '' or length(p_manifest) > 8000 then raise exception 'NexLoot: ungültige Prüfliste'; end if;
  if coalesce(p_sig, '') !~ '^[A-Za-z0-9+/=]+$' or length(p_sig) not between 100 and 1000 then
    raise exception 'NexLoot: ungültige Unterschrift';
  end if;
  if jsonb_typeof(p_files) <> 'object' then raise exception 'NexLoot: keine Dateien'; end if;
  for k in select jsonb_object_keys(p_files) loop
    if k not in ('NexLootCompanion.ps1', 'NexLootCore.ps1', 'NexLoot Companion starten.bat', 'NexLoot Companion einrichten.bat',
                 'NexLoot-Logo.png') then
      raise exception 'NexLoot: unbekannte Datei %', k;
    end if;
    if jsonb_typeof(p_files -> k) <> 'string' then raise exception 'NexLoot: Datei % ist kein Text', k; end if;
  end loop;
  if octet_length(p_files::text) > 2000000 then raise exception 'NexLoot: Update zu groß'; end if;
  select version into cur from public.nexloot_app_release where guild = p_guild;
  if cur is not null and not coalesce(p_force, false) and public.nexloot_app_vparts(p_version) <= public.nexloot_app_vparts(cur) then
    return jsonb_build_object('ok', false, 'version', cur, 'reason', 'nicht neuer');
  end if;
  insert into public.nexloot_app_release (guild, version, manifest, sig, files, pub_by, at)
  values (p_guild, p_version, p_manifest, p_sig, p_files, left(nullif(btrim(coalesce(p_by, '')), ''), 64), now())
  on conflict (guild) do update set version = excluded.version, manifest = excluded.manifest, sig = excluded.sig,
    files = excluded.files, pub_by = excluded.pub_by, at = excluded.at;
  return jsonb_build_object('ok', true, 'version', p_version);
end $function$;
revoke all on function public.nexloot_app_publish(p_guild text, p_secret text, p_version text, p_manifest text, p_sig text, p_files jsonb, p_by text, p_force boolean) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_app_publish(p_guild text, p_secret text, p_version text, p_manifest text, p_sig text, p_files jsonb, p_by text, p_force boolean) to anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_app_read(p_guild text, p_secret text, p_fn text, p_h text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare v jsonb; a jsonb; h text;
begin
  -- (den Zugang prüft jede dieser Funktionen selbst)
  case p_fn
    when 'nexloot_state_app' then v := public.nexloot_state_app(p_guild, p_secret);
    when 'nexloot_prio_list_app' then v := public.nexloot_prio_list_app(p_guild, p_secret);
    when 'nexloot_cons_list_app' then v := public.nexloot_cons_list_app(p_guild, p_secret);
    when 'nexloot_setups_live_app' then v := public.nexloot_setups_live_app(p_guild, p_secret);
    when 'nexloot_boss_best_app' then v := public.nexloot_boss_best_app(p_guild, p_secret);
    else raise exception 'NexLoot: unbekannte Abfrage';
  end case;
  -- die Setups tragen die Uhrzeit der Abfrage ("at"): zählt nicht mit, kommt aber immer aktuell zurück
  if p_fn = 'nexloot_setups_live_app' and jsonb_typeof(v) = 'object' then a := v->'at'; end if;
  h := md5(coalesce((case when a is null then v else v - 'at' end)::text, ''));
  if h = p_h then
    return jsonb_strip_nulls(jsonb_build_object('h', h, 'same', true, 'at', a));
  end if;
  return jsonb_build_object('h', h, 'v', v);
end $function$;
revoke all on function public.nexloot_app_read(p_guild text, p_secret text, p_fn text, p_h text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_app_read(p_guild text, p_secret text, p_fn text, p_h text) to anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_app_report(p_guild text, p_app jsonb, p_secret text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  aid text := btrim(coalesce(p_app->>'id', ''));
  kid bigint;
  sy timestamptz;
  lv text;
  lb text;
begin
  perform public.nexloot_check(p_guild, p_secret);
  if jsonb_typeof(p_app) <> 'object' or octet_length(p_app::text) > 20000 then raise exception 'NexLoot: ungültige Daten'; end if;
  if aid !~ '^[A-Za-z0-9-]{8,64}$' then raise exception 'NexLoot: ungültige App-Kennung'; end if;
  if p_secret like 'nlk1.%' then
    select id into kid from public.nexloot_keys where guild = p_guild and key_hash = encode(extensions.digest(p_secret, 'sha256'), 'hex');
  end if;
  if coalesce(p_app->>'synced', '') ~ '^\d{9,11}$' then sy := to_timestamp((p_app->>'synced')::bigint); end if;
  insert into public.nexloot_apps (guild, app_id, name, key_id, version, info, synced_at, seen_at)
    values (p_guild, aid, left(p_app->>'name', 64), kid, left(p_app->>'version', 20),
            case when jsonb_typeof(p_app->'info') = 'object' then p_app->'info' else '{}'::jsonb end, sy, now())
    on conflict (guild, app_id) do update
      set name = excluded.name, key_id = excluded.key_id, version = excluded.version, info = excluded.info,
          synced_at = coalesce(excluded.synced_at, public.nexloot_apps.synced_at), seen_at = now();
  select a.version, a.name into lv, lb from public.nexloot_apps a
   where a.guild = p_guild and a.seen_at > now() - interval '60 days' and a.version ~ '^\d{1,5}(\.\d{1,5}){0,3}$'
   order by public.nexloot_ver(a.version) desc, a.seen_at desc limit 1;
  return jsonb_build_object('ok', true, 'latest', lv, 'latest_by', lb,
    'key', (select k.name from public.nexloot_keys k where k.id = kid),
    'members_only', public.nexloot_members_only(p_guild),
    'shared_off', coalesce((select s.shared_off from public.nexloot_secret s where s.guild = p_guild), false));
end $function$;
revoke all on function public.nexloot_app_report(p_guild text, p_app jsonb, p_secret text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_app_report(p_guild text, p_app jsonb, p_secret text) to anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_app_vparts(p_v text)
 RETURNS integer[]
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select case when p_v ~ '^\d{1,4}\.\d{1,4}\.\d{1,4}$' then string_to_array(p_v, '.')::int[] else null end
$function$;
revoke all on function public.nexloot_app_vparts(p_v text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_app_vparts(p_v text) to anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_auth(p_guild text, p_secret text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  perform public.nexloot_check(p_guild, p_secret);
  return jsonb_build_object('ok', true);
end $function$;
revoke all on function public.nexloot_auth(p_guild text, p_secret text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_auth(p_guild text, p_secret text) to anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_boss_best_app(p_guild text, p_secret text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  perform public.nexloot_app_enter(p_guild, p_secret);
  return (
    select coalesce(jsonb_agg(jsonb_build_object('e', b.v->'e', 'n', b.v->'n', 'd', x.d, 't', x.t, 'ld', x.ld, 'lt', x.lt) order by (b.v->>'e')::integer), '[]'::jsonb)
      from jsonb_array_elements(public.nexloot_boss_kills_raw(p_guild)) as b(v),
           lateral (select (array_agg(y.d order by y.d, y.t))[1] as d, (array_agg(y.t order by y.d, y.t))[1] as t, (array_agg(y.d order by y.t desc))[1] as ld, max(y.t) as lt
                      from (select (z.k->>0)::bigint as t, round((z.k->>1)::numeric)::integer as d from jsonb_array_elements(b.v->'k') as z(k)) y) x
     where x.d is not null);
end $function$;
revoke all on function public.nexloot_boss_best_app(p_guild text, p_secret text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_boss_best_app(p_guild text, p_secret text) to anon, authenticated;
CREATE OR REPLACE FUNCTION public.nexloot_boss_kills(p_guild text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.nexloot_view_need(p_guild);
  return public.nexloot_boss_kills_raw(p_guild);
end $function$;
revoke all on function public.nexloot_boss_kills(p_guild text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_boss_kills(p_guild text) to anon, authenticated;
CREATE OR REPLACE FUNCTION public.nexloot_boss_kills_raw(p_guild text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v jsonb;
begin
  with rep as (
    select r.start_ms, r.zone, r.fights, r.code from public.nexloot_wcl_reports r
      join public.nexloot_wcl_state st on st.guild = r.guild and st.src = public.nexloot_wcl_src(public.nexloot_wcl_cfg(p_guild))
     where r.guild = p_guild and not r.hidden and jsonb_typeof(r.fights) = 'array'
  ), w as (
    -- Warcraft Logs zählt bei manchen Bossen 250000 zur ID dazu
    select x.e - case when x.e between 250001 and 299999 then 250000 else 0 end as e, nullif(x.n, '') as n, rep.zone as i, (rep.start_ms + x.s) / 1000.0 as t,
           greatest(coalesce(x.d, 0), 0) / 1000.0 as d, coalesce(x.k, false) as ok, coalesce(nullif(x.m, 0), x.z, 0) as sz, 1 as lg, rep.code as c, x.i as fi
      from rep, jsonb_to_recordset(rep.fights) as x(e int, i int, n text, s bigint, d numeric, k boolean, z int, m int)
     where x.e > 0 and x.s is not null
  ), a as (
    select f.e, nullif(max(f.boss), '') as n, nullif(max(f.inst), '') as i, f.t::numeric as t, coalesce(max(f.d), 0)::numeric as d, bool_or(coalesce(f.ok, false)) as ok,
           count(distinct f.name)::int as sz, 0 as lg, null::text as c, null::int as fi
      from public.nexloot_cons_fights f where f.guild = p_guild and f.e > 0 group by f.e, f.t
  ), ai as (
    select a.i from a where a.i is not null group by a.i having max(a.sz) >= 6 -- (ein Dungeon zu zweit ist kein Raid)
  ), u as (
    select * from w where sz = 0 or sz >= 8
    union all
    select * from a where a.sz >= 6 or a.i in (select ai.i from ai)
  ), l as (
    select u.*, lag(u.t) over (partition by u.e order by u.t, u.lg desc) as vor from u
  ), g as (
    select l.*, count(*) filter (where l.vor is null or l.t - l.vor > 45) over (partition by l.e order by l.t, l.lg desc rows unbounded preceding) as nr from l
  ), p as ( -- ein Pull; die Dauer aus dem Log, wenn es einen gibt
    select g.e, g.nr, min(g.t) as t, bool_or(g.ok) as ok, max(g.lg) as lg, max(g.sz) as sz,
           coalesce(max(g.d) filter (where g.lg = 1 and g.ok), max(g.d) filter (where g.ok), max(g.d)) as d,
           (array_agg(jsonb_build_array(g.c, g.fi) order by g.d desc, g.c) filter (where g.lg = 1 and g.ok and g.fi > 0))[1] as lk from g group by g.e, g.nr
  ), q as (
    select p.* from p
     where ((p.ok and p.d >= 10) or (not p.ok and (p.d >= 20 or p.d = 0))) -- (gleich wieder zurückgesetzt: kein Versuch; Dauer 0 = unbekannt)
       -- derselbe Kampf, gemeldet von Einzelnen mit falsch gehender Uhr: zählt nicht noch einmal
       and not (p.lg = 0 and p.sz < 6 and exists (select 1 from p o where o.e = p.e and o.nr <> p.nr and o.ok = p.ok and abs(o.t - p.t) < 1800
                                                     and abs(o.d - p.d) <= 3 and (o.lg = 1 or o.sz > p.sz)))
  ), k1 as (
    select q.e, min(q.t) as t from q where q.ok group by q.e
  ), nm as (
    -- Name und Instanz lieber wie im Spiel (Warcraft Logs nennt manche Bosse anders)
    select g.e, (array_agg(g.n order by g.lg, g.t desc) filter (where g.n is not null))[1] as n,
           (array_agg(g.i order by g.lg, g.t desc) filter (where g.i is not null))[1] as i from g group by g.e
  ), b as (
    select q.e, max(q.t) as zuletzt,
           coalesce(jsonb_agg(jsonb_build_array(floor(q.t)::bigint, round(q.d, 1)) order by q.t) filter (where q.ok), '[]'::jsonb) as k,
           count(*) filter (where not q.ok) as w,
           count(*) filter (where not q.ok and (k1.t is null or q.t < k1.t)) as w1,
           -- (0.62.1) Log und Kampf zum Rekord (auf ganze Sekunden, bei gleicher Zeit der erste) und zum letzten Kill
           (array_agg(q.lk order by round(round(q.d, 1)), q.t) filter (where q.ok))[1] as lr, (array_agg(q.lk order by q.t desc) filter (where q.ok))[1] as ll
      from q left join k1 on k1.e = q.e group by q.e
  )
  select coalesce(jsonb_agg(jsonb_build_object('e', b.e, 'n', left(coalesce(nm.n, 'Boss ' || b.e), 80), 'i', left(coalesce(nm.i, ''), 80), 'k', b.k, 'w', b.w, 'w1', b.w1)
                            || case when b.lr is not null then jsonb_build_object('l', b.lr) else '{}'::jsonb end || case when b.ll is distinct from b.lr and b.ll is not null then jsonb_build_object('ll', b.ll) else '{}'::jsonb end
                            order by b.zuletzt, b.e), '[]'::jsonb)
    into v from b join nm on nm.e = b.e;
  return v;
end $function$;
revoke all on function public.nexloot_boss_kills_raw(p_guild text) from public, anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_boss_loot_put(p_guild text, p_items jsonb, p_by text, p_secret text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  x jsonb; ee integer; it bigint; cc integer; t0 bigint; t1 bigint; n integer := 0;
  upby text := left(coalesce(p_by, ''), 64);
begin
  perform public.nexloot_check(p_guild, p_secret);
  if p_items is null or jsonb_typeof(p_items) <> 'array' then return jsonb_build_object('ok', true, 'items', 0); end if;
  if jsonb_array_length(p_items) > 3000 then raise exception 'NexLoot: zu viele Einträge auf einmal'; end if;
  for x in select value from jsonb_array_elements(p_items) loop
    if jsonb_typeof(x) <> 'object' then continue; end if;
    ee := case when (x->>'e') ~ '^\d{1,8}$' then (x->>'e')::integer end;
    it := case when (x->>'item') ~ '^\d{1,8}$' then (x->>'item')::bigint end;
    if ee is null or ee <= 0 or it is null or it <= 0 then continue; end if;
    cc := case when (x->>'c') ~ '^\d{1,5}$' then greatest(1, (x->>'c')::integer) else 1 end;
    t0 := case when (x->>'t0') ~ '^\d{9,11}$' then (x->>'t0')::bigint end;
    t1 := case when (x->>'t') ~ '^\d{9,11}$' then (x->>'t')::bigint end;
    insert into public.nexloot_boss_loot as l (guild, e, item, boss, inst, c, first_at, last_at, up_by, up_at)
      values (p_guild, ee, it, nullif(left(btrim(coalesce(x->>'n', '')), 80), ''), nullif(left(btrim(coalesce(x->>'i', '')), 80), ''),
              cc, coalesce(t0, t1), coalesce(t1, t0), upby, now())
      on conflict (guild, e, item) do update set
        boss = coalesce(excluded.boss, l.boss), inst = coalesce(excluded.inst, l.inst), c = greatest(l.c, excluded.c),
        first_at = least(coalesce(l.first_at, excluded.first_at), coalesce(excluded.first_at, l.first_at)),
        last_at = greatest(coalesce(l.last_at, excluded.last_at), coalesce(excluded.last_at, l.last_at)),
        up_by = excluded.up_by, up_at = now();
    n := n + 1;
  end loop;
  return jsonb_build_object('ok', true, 'items', n);
end $function$;
revoke all on function public.nexloot_boss_loot_put(p_guild text, p_items jsonb, p_by text, p_secret text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_boss_loot_put(p_guild text, p_items jsonb, p_by text, p_secret text) to anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_can_view(p_guild text)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare did text;
begin
  -- nexloot-0.52
  if session_user <> 'authenticator' then return true; end if;                  -- direkt in der Datenbank (SQL Editor, Zeitpläne)
  if current_setting('nexloot.app', true) = p_guild then return true; end if;  -- Companion-App mit Zugang (nexloot_*_app)
  if coalesce(nullif(current_setting('request.jwt.claim.role', true), ''),
              nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'role') = 'service_role' then return true; end if;
  if not public.nexloot_members_only(p_guild) then return true; end if;
  did := public.nexloot_viewer_did();
  if did is null then return false; end if;
  return exists (select 1 from public.nexloot_users u where u.guild = p_guild and u.discord_id = did and u.role = 'officer')
      or exists (select 1 from public.nexloot_links l
                   join public.nexloot_members m on m.guild = l.guild and m.name = l.char_name
                  where l.guild = p_guild and l.discord_id = did and l.ok and m.in_guild);
end $function$;
revoke all on function public.nexloot_can_view(p_guild text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_can_view(p_guild text) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_can_view_guild(p_guild text)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  return public.nexloot_public_guild(p_guild) or public.nexloot_can_view(p_guild);
end $function$;
revoke all on function public.nexloot_can_view_guild(p_guild text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_can_view_guild(p_guild text) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_check(p_guild text, p_secret text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare r jsonb; ok boolean;
begin
  -- nexloot-0.52: eigener Zugang eines Offiziers (nexloot_zugang.sql) oder das gemeinsame Schreib-Passwort
  if p_secret like 'nlk1.%' then
    if to_regprocedure('public.nexloot_key_ok(text,text)') is not null then
      execute 'select public.nexloot_key_ok($1, $2)' into ok using p_guild, p_secret;
    end if;
    if coalesce(ok, false) then return; end if;
    raise exception 'NexLoot: Zugang gesperrt oder unbekannt - bitte einen neuen Verbindungscode holen' using errcode = '28P01';
  end if;
  select to_jsonb(s) into r from public.nexloot_secret s where guild = p_guild;
  if r is null or p_secret is null or extensions.crypt(p_secret, r->>'pw_hash') <> r->>'pw_hash' then
    raise exception 'NexLoot: falsches Schreib-Passwort' using errcode = '28P01';
  end if;
  if coalesce((r->>'shared_off')::boolean, false) then
    raise exception 'NexLoot: Das gemeinsame Schreib-Passwort ist abgeschaltet - bitte den eigenen Verbindungscode aus der Webapp verwenden' using errcode = '28P01';
  end if;
end $function$;
revoke all on function public.nexloot_check(p_guild text, p_secret text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_check(p_guild text, p_secret text) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_claim(p_guild text, p_char text, p_fav boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  u public.nexloot_users;
  cur public.nexloot_links;
  had boolean;
  n int;
  ch text := btrim(coalesce(p_char, ''));
  off boolean;
begin
  -- nexloot-0.52: offene Verknüpfungen (noch nicht bestätigt) eines anderen Kontos werden übernommen -
  -- bestätigen kann sie nur, wer den Charakter im Spiel spielt (/nex code) oder ein Offizier
  u := public.nexloot_touch(p_guild);
  off := u.role = 'officer';
  if ch = '' or length(ch) > 64 then raise exception 'NexLoot: ungültiger Charakter'; end if;
  if not public.nexloot_known_char(p_guild, ch) then raise exception 'NexLoot: Charakter % ist nicht in der Gilde', ch; end if;
  select * into cur from public.nexloot_links where guild = p_guild and char_name = ch for update;
  had := found;
  if had and cur.discord_id <> u.discord_id and cur.ok then
    raise exception 'NexLoot: % ist schon mit einem anderen Discord-Konto verknüpft - bitte an einen Offizier wenden', ch;
  end if;
  select count(*) into n from public.nexloot_links where guild = p_guild and discord_id = u.discord_id;
  if (not had or cur.discord_id <> u.discord_id) and n >= 12 then raise exception 'NexLoot: höchstens 12 Charaktere pro Discord-Konto'; end if;
  if had and cur.discord_id = u.discord_id then
    -- schon meiner: Favorit merken; offen und ohne gültigen Code -> neuer Code
    update public.nexloot_links set fav = fav or coalesce(p_fav, false), at = now(),
           code = case when not ok and (code is null or code_at < now() - interval '7 days') then public.nexloot_new_code() else code end,
           code_at = case when not ok and (code is null or code_at < now() - interval '7 days') then now() else code_at end
     where guild = p_guild and char_name = ch;
  else
    if had then delete from public.nexloot_links where guild = p_guild and char_name = ch; end if;
    insert into public.nexloot_links (guild, char_name, discord_id, fav, set_by, ok, ok_by, ok_at, code, code_at)
      values (p_guild, ch, u.discord_id, coalesce(p_fav, false) or n = 0, 'self',
              off, case when off then left(coalesce(u.name, 'Offizier'), 64) end, case when off then now() end,
              case when off then null else public.nexloot_new_code() end, case when off then null else now() end);
    if had then perform public.nexloot_fix_fav(p_guild, cur.discord_id); end if;
  end if;
  if coalesce(p_fav, false) or n = 0 then
    update public.nexloot_links set fav = (char_name = ch) where guild = p_guild and discord_id = u.discord_id;
  end if;
  return public.nexloot_me_json(p_guild, u);
end $function$;
revoke all on function public.nexloot_claim(p_guild text, p_char text, p_fav boolean) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_claim(p_guild text, p_char text, p_fav boolean) to authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_claim_code(p_guild text, p_char text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare u public.nexloot_users;
begin
  u := public.nexloot_touch(p_guild);
  update public.nexloot_links set code = public.nexloot_new_code(), code_at = now()
   where guild = p_guild and char_name = p_char and discord_id = u.discord_id and not ok;
  if not found then raise exception 'NexLoot: keine offene Verknüpfung mit %', p_char; end if;
  return public.nexloot_me_json(p_guild, u);
end $function$;
revoke all on function public.nexloot_claim_code(p_guild text, p_char text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_claim_code(p_guild text, p_char text) to authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_comp(p_guild text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.nexloot_need_officer(p_guild);
  return jsonb_build_object(
    'rules', coalesce((select s.value from public.nexloot_settings s where s.guild = p_guild and s.key = 'comp_rules'), '{}'::jsonb),
    'items', coalesce((select s.value from public.nexloot_settings s where s.guild = p_guild and s.key = 'item_boss'), '{}'::jsonb),
    'loot', coalesce((
      select jsonb_agg(jsonb_build_object('e', q.e, 'n', q.boss, 'i', q.inst, 'items', q.items) order by q.inst, q.e)
        from (select l.e, max(l.boss) as boss, max(l.inst) as inst,
                     jsonb_agg(jsonb_build_object('id', l.item, 'c', l.c) order by l.c desc, l.item) as items
                from public.nexloot_boss_loot l where l.guild = p_guild group by l.e) q), '[]'::jsonb));
end $function$;
revoke all on function public.nexloot_comp(p_guild text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_comp(p_guild text) to authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_comp_rules_set(p_guild text, p_rules jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare me public.nexloot_users;
begin
  me := public.nexloot_need_officer(p_guild);
  if p_rules is null or jsonb_typeof(p_rules) <> 'object' then raise exception 'NexLoot: ungültige Regeln'; end if;
  if length(p_rules::text) > 30000 then raise exception 'NexLoot: Regeln zu groß'; end if;
  insert into public.nexloot_settings (guild, key, value, updated_by, updated_at) values (p_guild, 'comp_rules', p_rules, me.name, now())
    on conflict (guild, key) do update set value = excluded.value, updated_by = excluded.updated_by, updated_at = now();
  return p_rules;
end $function$;
revoke all on function public.nexloot_comp_rules_set(p_guild text, p_rules jsonb) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_comp_rules_set(p_guild text, p_rules jsonb) to authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_cons_clean(p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
AS $function$
declare
  out jsonb := '[]'::jsonb;
  s jsonb;
  o jsonb;
  k text;
  n text;
begin
  if p is null or jsonb_typeof(p) <> 'array' or jsonb_array_length(p) > 40 then return null; end if;
  for s in select value from jsonb_array_elements(p) loop
    if jsonb_typeof(s) <> 'object' then return null; end if;
    k := case when jsonb_typeof(s->'k') = 'string' then s->>'k' end;
    if k is null or k not in ('F', 'E', 'S', 'W', 'O', 'J', 'A') then return null; end if; -- 0.63.0: A Munition
    o := jsonb_build_object('k', k, 'on', coalesce(jsonb_typeof(s->'on') = 'boolean' and (s->>'on')::boolean, false),
                            'i', public.nexloot_cons_ids(s->'i'));
    if jsonb_typeof(s->'g') = 'string' and length(s->>'g') between 1 and 60 and s->>'g' !~ '[~^,|[:cntrl:]]' then
      o := o || jsonb_build_object('g', s->>'g');
    end if;
    if jsonb_typeof(s->'p') = 'number' and (s->>'p') ~ '^[1-9][0-9]{0,8}$' then o := o || jsonb_build_object('p', (s->>'p')::bigint); end if;
    if jsonb_typeof(s->'own') = 'boolean' and (s->>'own')::boolean then
      o := o || jsonb_build_object('own', true, 'c', public.nexloot_cons_ids(s->'c'));
    end if;
    if jsonb_typeof(s->'n') = 'string' then
      n := btrim(regexp_replace(s->>'n', '[~^,|[:cntrl:]]', ' ', 'g'));
      if n <> '' then o := o || jsonb_build_object('n', left(n, 40)); end if;
    end if;
    out := out || jsonb_build_array(o);
  end loop;
  return out;
end $function$;
revoke all on function public.nexloot_cons_clean(p jsonb) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_cons_clean(p jsonb) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_cons_data(p_guild text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_object_agg(spec, jsonb_strip_nulls(jsonb_build_object('at', at, 'by', by_name, 'slots', slots))), '{}'::jsonb)
    from public.nexloot_cons where guild = p_guild
$function$;
revoke all on function public.nexloot_cons_data(p_guild text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_cons_data(p_guild text) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_cons_fights(p_guild text, p_days integer DEFAULT 120)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare who text; pub boolean; since bigint;
begin
  pub := coalesce((select s.value = 'true'::jsonb from public.nexloot_settings s where s.guild = p_guild and s.key = 'cons_public'), false);
  who := public.nexloot_cons_viewer(p_guild);
  if who is null and pub then
    raise exception 'NexLoot: Consumables je Bosskampf sehen nur Mitglieder (mit Discord anmelden und den Charakter bestätigen)'
      using errcode = '42501';
  end if;
  if who is null or (who <> 'officer' and not pub) then
    raise exception 'NexLoot: Consumables je Bosskampf sehen nur Offiziere (in der Verwaltung für alle Mitglieder freigeben)'
      using errcode = '42501';
  end if;
  since := extract(epoch from now())::bigint - greatest(1, least(coalesce(p_days, 120), 400)) * 86400;
  return jsonb_build_object('public', pub, 'officer', who = 'officer',
    'f', coalesce((select jsonb_agg(jsonb_build_object('t', f.t, 'e', f.e, 'n', f.name, 'b', f.boss, 'ok', f.ok, 'd', f.d, 'i', f.inst,
                                                       'p', f.prof, 'm', f.miss, 'x', f.ran, 'ap', f.ap)
                                    || case when f.pk is not null and (case when jsonb_typeof(f.miss) = 'array' then jsonb_array_length(f.miss) else 0 end) > 0
                                            then jsonb_build_object('k', f.pk) else '{}'::jsonb end -- 0.61.0
                                    order by f.t, f.name)
                     from public.nexloot_cons_fights f where f.guild = p_guild and f.t >= since), '[]'::jsonb),
    's', coalesce((select jsonb_agg(jsonb_build_array(k.t, k.e, k.set_by, extract(epoch from k.at)::bigint) order by k.t, k.e)
                     from public.nexloot_cons_skip k where k.guild = p_guild and k.t >= since - 1200), '[]'::jsonb)); -- 0.61.2
end $function$;
revoke all on function public.nexloot_cons_fights(p_guild text, p_days integer) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_cons_fights(p_guild text, p_days integer) to anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_cons_fights_put(p_guild text, p_items jsonb, p_by text, p_secret text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  x jsonb; tt bigint; t0 bigint; ee integer; nm text; n integer := 0; dd integer; tmin bigint; tmax bigint;
  yt bigint; yd integer; yok boolean;
  upby text := left(coalesce(p_by, ''), 64);
begin
  perform public.nexloot_check(p_guild, p_secret);
  if p_items is null or jsonb_typeof(p_items) <> 'array' then return jsonb_build_object('ok', true, 'items', 0); end if;
  if jsonb_array_length(p_items) > 5000 then raise exception 'NexLoot: zu viele Bosskämpfe auf einmal'; end if;
  for x in select value from jsonb_array_elements(p_items) loop
    if jsonb_typeof(x) <> 'object' then continue; end if;
    nm := btrim(coalesce(x->>'n', ''));
    tt := case when (x->>'t') ~ '^\d{9,11}$' then (x->>'t')::bigint end;
    ee := case when (x->>'e') ~ '^\d{1,9}$' then (x->>'e')::integer else 0 end;
    if nm = '' or length(nm) > 64 or tt is null then continue; end if;
    t0 := null;
    select f.t into t0 from public.nexloot_cons_fights f
     where f.guild = p_guild and f.e = ee and f.t between tt - 20 and tt + 20 and f.t <> tt
     order by abs(f.t - tt), f.t limit 1;
    if t0 is not null and not exists (select 1 from public.nexloot_cons_fights f where f.guild = p_guild and f.e = ee and f.t = tt) then
      tt := t0;
    end if;
    dd := case when (x->>'d') ~ '^\d{1,6}$' then (x->>'d')::integer end;
    yt := null; yd := null; yok := null;
    if coalesce(dd, 0) > 0 then -- 0.58.0: alte Zeile im abgespaltenen Pull weg (0.58.2: nur, wenn er vor dem Ende dieses Pulls begann)
      delete from public.nexloot_cons_fights f
       where f.guild = p_guild and f.e = ee and f.name = nm and f.t > tt and f.t <= tt + dd + 15 and coalesce(f.d, 0) = 0
         and not exists (select 1 from public.nexloot_cons_fights g where g.guild = p_guild and g.e = ee and g.t = f.t and coalesce(g.d, 0) > 0);
    else -- 0.58.2: ohne Dauer und begonnen, bevor ein Pull desselben Bosses zu Ende war: gehört zu dem (abgespalten von älteren
         -- Addons) - steht der Spieler dort schon, weglassen
      select f.t, max(coalesce(f.d, 0)), bool_or(f.ok) into yt, yd, yok from public.nexloot_cons_fights f
       where f.guild = p_guild and f.e = ee and f.t < tt and f.t >= tt - 3600
       group by f.t having max(coalesce(f.d, 0)) > 0 and tt <= f.t + max(coalesce(f.d, 0)) + 15
       order by f.t desc limit 1;
      if yt is not null then
        if exists (select 1 from public.nexloot_cons_fights f where f.guild = p_guild and f.e = ee and f.t = yt and f.name = nm) then continue; end if;
        tt := yt; dd := yd; -- (mit Dauer und Ausgang dieses Pulls)
      end if;
    end if;
    tmin := least(coalesce(tmin, tt), tt); tmax := greatest(coalesce(tmax, tt), tt);
    insert into public.nexloot_cons_fights as f (guild, t, e, name, boss, ok, d, inst, prof, miss, ran, ap, up_by, up_at, pk)
      values (p_guild, tt, ee, nm, left(nullif(btrim(coalesce(x->>'b', '')), ''), 80),
              coalesce(yok, coalesce(x->>'ok', '') in ('true', '1')),
              dd,
              left(nullif(btrim(coalesce(x->>'i', '')), ''), 80),
              left(nullif(btrim(coalesce(x->>'p', '')), ''), 40),
              public.nexloot_cons_slots(x->'m'), public.nexloot_cons_ran(x->'x'),
              coalesce(x->>'ap', '') in ('true', '1'), upby, now(),
              case when (x->>'k') ~ '^[0-9ASWOYZ]{1,12}(,[0-9ASWOYZ]{1,12}){0,79}$' then x->>'k' end) -- 0.61.0
    on conflict (guild, t, e, name) do update
      set boss = coalesce(excluded.boss, f.boss), ok = f.ok or excluded.ok, d = greatest(coalesce(f.d, 0), coalesce(excluded.d, 0)),
          inst = coalesce(excluded.inst, f.inst),
          prof = case when f.ap or not excluded.ap then coalesce(excluded.prof, f.prof) else f.prof end,
          miss = case when f.ap or not excluded.ap then public.nexloot_cons_korr(excluded.miss, f.korr) else f.miss end, -- (0.58.3: korr)
          ran  = case when f.ap or not excluded.ap then public.nexloot_cons_korr(excluded.ran, f.korr) else f.ran end,
          ap   = f.ap and excluded.ap,
          pk   = coalesce(excluded.pk, f.pk), -- 0.61.0
          up_by = excluded.up_by, up_at = now();
    n := n + 1;
  end loop;
  delete from public.nexloot_cons_fights where guild = p_guild and t < extract(epoch from now())::bigint - 400 * 86400;
  if tmin is not null then perform public.nexloot_cons_merge_split(p_guild, tmin - 86400, tmax + 86400); end if; -- 0.58.0
  return jsonb_build_object('ok', true, 'items', n);
end $function$;
revoke all on function public.nexloot_cons_fights_put(p_guild text, p_items jsonb, p_by text, p_secret text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_cons_fights_put(p_guild text, p_items jsonb, p_by text, p_secret text) to anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_cons_hist(p_guild text, p_days integer DEFAULT 182)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare who text; pub boolean; since bigint; res jsonb;
begin
  pub := coalesce((select s.value = 'true'::jsonb from public.nexloot_settings s where s.guild = p_guild and s.key = 'cons_public'), false);
  who := public.nexloot_cons_viewer(p_guild);
  if who is null and pub then
    raise exception 'NexLoot: Consumables je Bosskampf sehen nur Mitglieder (mit Discord anmelden und den Charakter bestätigen)'
      using errcode = '42501';
  end if;
  if who is null or (who <> 'officer' and not pub) then
    raise exception 'NexLoot: Consumables je Bosskampf sehen nur Offiziere (in der Verwaltung für alle Mitglieder freigeben)'
      using errcode = '42501';
  end if;
  since := extract(epoch from now())::bigint - greatest(1, least(coalesce(p_days, 182), 400)) * 86400;
  with pl as (
    select f.t, f.e, max(coalesce(f.d, 0)) as d, bool_or(f.ok) as ok, max(f.inst) as inst
      from public.nexloot_cons_fights f where f.guild = p_guild and f.t >= since
       and not exists (select 1 from public.nexloot_cons_skip k where k.guild = f.guild and k.t = f.t and k.e = f.e) -- 0.61.2
     group by f.t, f.e),
  pe as (
    select pl.*, max(pl.t + pl.d) over (order by pl.t, pl.e rows between unbounded preceding and 1 preceding) as prev_end from pl),
  pn as (
    select pe.*, sum(case when pe.prev_end is null or pe.t - pe.prev_end > 4 * 3600 then 1 else 0 end) over (order by pe.t, pe.e) as ev from pe),
  evs as (
    select pn.ev, min(pn.t) as s, max(pn.t + pn.d) as en, count(*) as n, count(*) filter (where pn.ok) as k,
           count(*) filter (where pn.d > 0 and pn.d < 20) as ns, mode() within group (order by pn.inst) as inst
      from pn group by pn.ev),
  pp as (
    select pn.ev, f.name, count(*) as n, count(*) filter (where jsonb_array_length(f.miss) > 0) as bad,
           count(*) filter (where pn.d > 0 and pn.d < 20) as ns,
           count(*) filter (where pn.d > 0 and pn.d < 20 and jsonb_array_length(f.miss) > 0) as bs
      from public.nexloot_cons_fights f join pn on pn.t = f.t and pn.e = f.e
     where f.guild = p_guild and f.t >= since group by pn.ev, f.name),
  pq as ( -- 0.58.1: je Spec die fehlenden Pflicht-Plaetze (fuer die anteilige Quote)
    select pn.ev, f.name, coalesce(f.prof, '') as prof, count(*) as n, count(*) filter (where pn.d > 0 and pn.d < 20) as ns,
           coalesce(sum(jsonb_array_length(f.miss)), 0) as mi,
           coalesce(sum(jsonb_array_length(f.miss)) filter (where pn.d > 0 and pn.d < 20), 0) as mis
      from public.nexloot_cons_fights f join pn on pn.t = f.t and pn.e = f.e
     where f.guild = p_guild and f.t >= since group by pn.ev, f.name, coalesce(f.prof, ''))
  select jsonb_build_object('public', pub, 'officer', who = 'officer',
    'ev', coalesce((select jsonb_agg(jsonb_build_array(evs.s, evs.en, evs.n, evs.k, evs.ns, evs.inst) order by evs.ev) from evs), '[]'::jsonb),
    'p', coalesce((select jsonb_agg(jsonb_build_array(pp.ev - 1, pp.name, pp.n, pp.bad, pp.ns, pp.bs) order by pp.ev, pp.name) from pp), '[]'::jsonb),
    'q', coalesce((select jsonb_agg(jsonb_build_array(pq.ev - 1, pq.name, pq.prof, pq.n, pq.ns, pq.mi, pq.mis) order by pq.ev, pq.name, pq.prof) from pq), '[]'::jsonb))
    into res;
  return res;
end $function$;
revoke all on function public.nexloot_cons_hist(p_guild text, p_days integer) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_cons_hist(p_guild text, p_days integer) to anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_cons_ids(v jsonb, maxn integer DEFAULT 60)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select coalesce((select jsonb_agg(to_jsonb(x.n) order by x.o) from (
      select (e #>> '{}')::bigint as n, o from jsonb_array_elements(case when jsonb_typeof(v) = 'array' then v else '[]'::jsonb end)
        with ordinality t(e, o)
       where jsonb_typeof(e) = 'number' and (e #>> '{}') ~ '^[1-9][0-9]{0,8}$'
       order by o limit maxn) x), '[]'::jsonb)
$function$;
revoke all on function public.nexloot_cons_ids(v jsonb, maxn integer) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_cons_ids(v jsonb, maxn integer) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_cons_korr(v jsonb, k text[])
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case
    when v is null or k is null or cardinality(k) = 0 then v
    when jsonb_typeof(v) = 'array' then coalesce((select jsonb_agg(x.e order by x.i) from jsonb_array_elements(v) with ordinality x(e, i)
                                                   where split_part(x.e #>> '{}', '|', 1) <> all (k)), '[]'::jsonb)
    when jsonb_typeof(v) = 'object' then coalesce((select jsonb_object_agg(x.key, x.value) from jsonb_each(v) x
                                                    where split_part(x.key, '|', 1) <> all (k)), '{}'::jsonb)
    else v end
$function$;
revoke all on function public.nexloot_cons_korr(v jsonb, k text[]) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_cons_korr(v jsonb, k text[]) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_cons_list(p_guild text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  perform public.nexloot_view_need(p_guild);
  return public.nexloot_cons_data(p_guild);
end $function$;
revoke all on function public.nexloot_cons_list(p_guild text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_cons_list(p_guild text) to anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_cons_list_app(p_guild text, p_secret text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  perform public.nexloot_app_enter(p_guild, p_secret);
  return public.nexloot_cons_data(p_guild);
end $function$;
revoke all on function public.nexloot_cons_list_app(p_guild text, p_secret text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_cons_list_app(p_guild text, p_secret text) to anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_cons_merge_split(p_guild text, p_from bigint, p_to bigint)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare x record; y record; n integer := 0;
begin
  for x in
    select f.t, f.e, bool_or(f.ok) as ok from public.nexloot_cons_fights f
     where f.guild = p_guild and f.t between p_from and p_to
     group by f.t, f.e having bool_and(coalesce(f.d, 0) = 0)
     order by f.t
  loop
    y := null;
    select f.t, max(coalesce(f.d, 0)) as d, bool_or(f.ok) as ok into y from public.nexloot_cons_fights f
     where f.guild = p_guild and f.e = x.e and f.t < x.t and f.t >= x.t - 86400
     group by f.t order by f.t desc limit 1;
    if y.t is null then continue; end if;
    if y.d > 0 then
      if x.t > y.t + y.d + 15 then continue; end if; -- (begann nach dem Ende: eigener Pull)
      delete from public.nexloot_cons_fights a
       where a.guild = p_guild and a.e = x.e and a.t = x.t
         and exists (select 1 from public.nexloot_cons_fights b where b.guild = p_guild and b.e = x.e and b.t = y.t and b.name = a.name);
    else -- (der Pull davor hat selbst keine Dauer: nur kurz danach, gleich ausgegangen, niemand doppelt)
      if x.t > y.t + 180 or x.ok is distinct from y.ok then continue; end if;
      if exists (select 1 from public.nexloot_cons_fights a join public.nexloot_cons_fights b
                   on b.guild = a.guild and b.e = a.e and b.name = a.name and b.t = y.t
                  where a.guild = p_guild and a.e = x.e and a.t = x.t) then continue; end if;
    end if;
    update public.nexloot_cons_fights f set t = y.t, d = nullif(y.d, 0), ok = case when y.d > 0 then y.ok else f.ok end, up_at = now()
     where f.guild = p_guild and f.e = x.e and f.t = x.t;
    n := n + 1;
  end loop;
  return n;
end $function$;
revoke all on function public.nexloot_cons_merge_split(p_guild text, p_from bigint, p_to bigint) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_cons_merge_split(p_guild text, p_from bigint, p_to bigint) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_cons_public_set(p_guild text, p_on boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare me public.nexloot_users;
begin
  me := public.nexloot_need_officer(p_guild);
  insert into public.nexloot_settings (guild, key, value, updated_by)
    values (p_guild, 'cons_public', to_jsonb(coalesce(p_on, false)), left(coalesce(me.name, 'Offizier'), 64))
    on conflict (guild, key) do update set value = excluded.value, updated_by = excluded.updated_by, updated_at = now();
  return jsonb_build_object('public', coalesce(p_on, false));
end $function$;
revoke all on function public.nexloot_cons_public_set(p_guild text, p_on boolean) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_cons_public_set(p_guild text, p_on boolean) to authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_cons_push(p_guild text, p_lists jsonb, p_secret text)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  r record;
  sl jsonb;
  a bigint;
  nb int := 0;
  cnt int;
  lim bigint := extract(epoch from now())::bigint + 600;
begin
  perform public.nexloot_check(p_guild, p_secret);
  if p_lists is null or jsonb_typeof(p_lists) <> 'object' then return 0; end if;
  for r in select key, value from jsonb_each(p_lists) loop
    if r.key !~ '^[A-Z]{2,12}:[A-Z]{2,8}$' or jsonb_typeof(r.value) <> 'object' or jsonb_typeof(r.value->'at') <> 'number'
       or (r.value->>'at') !~ '^[1-9][0-9]{0,11}$' then continue; end if;
    a := (r.value->>'at')::bigint;
    if a > lim then continue; end if;
    sl := null;
    if jsonb_typeof(r.value->'slots') = 'array' then
      sl := public.nexloot_cons_clean(r.value->'slots');
      if sl is null then continue; end if;                                  -- ungültig: nicht übernehmen
    end if;
    insert into public.nexloot_cons as c (guild, spec, at, by_name, slots, updated_at)
      values (p_guild, r.key, a, left(nullif(btrim(coalesce(r.value->>'by', '')), ''), 60), sl, now())
      on conflict (guild, spec) do update set at = excluded.at, by_name = excluded.by_name, slots = excluded.slots, updated_at = now()
      where c.at < excluded.at;
    get diagnostics cnt = row_count;
    nb := nb + cnt;
  end loop;
  return nb;
end $function$;
revoke all on function public.nexloot_cons_push(p_guild text, p_lists jsonb, p_secret text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_cons_push(p_guild text, p_lists jsonb, p_secret text) to anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_cons_ran(v jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case when exists (select 1 from jsonb_each_text(q.r) x where x.value::bigint > 0) then q.r else '{}'::jsonb end
    from (select coalesce((select jsonb_object_agg(k, least(x::bigint, 36000)) from (
      select e.key as k, e.value #>> '{}' as x from jsonb_each(case when jsonb_typeof(v) = 'object' then v else '{}'::jsonb end) e
       where e.key ~ '^[FESWOJA]\|[^|]{0,60}\|[^|]{0,60}\|[0-9]{0,9}$' and (e.value #>> '{}') ~ '^[0-9]{1,6}$' limit 30) s), '{}'::jsonb) as r) q
$function$;
revoke all on function public.nexloot_cons_ran(v jsonb) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_cons_ran(v jsonb) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_cons_set(p_guild text, p_spec text, p_slots jsonb, p_base bigint DEFAULT NULL::bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  me public.nexloot_users;
  old public.nexloot_cons;
  sl jsonb := null;
  a bigint;
  who text;
begin
  me := public.nexloot_need_officer(p_guild);
  if p_spec is null or p_spec !~ '^[A-Z]{2,12}:[A-Z]{2,8}$' then raise exception 'NexLoot: unbekannte Spec'; end if;
  if p_slots is not null and jsonb_typeof(p_slots) <> 'null' then
    sl := public.nexloot_cons_clean(p_slots);
    if sl is null then raise exception 'NexLoot: ungültige Pflichtliste'; end if;
  end if;
  select * into old from public.nexloot_cons where guild = p_guild and spec = p_spec for update;
  if found and p_base is not null and old.at > p_base then
    raise exception 'NexLoot: % hat die Pflichtliste inzwischen geändert - bitte neu laden', coalesce(old.by_name, 'jemand');
  end if;
  a := greatest(extract(epoch from now())::bigint, coalesce(old.at, 0) + 1);
  select l.char_name into who from public.nexloot_links l
   where l.guild = p_guild and l.discord_id = me.discord_id and l.ok order by l.fav desc, l.char_name limit 1;
  who := left(coalesce(who, me.name, 'Webapp'), 60);
  insert into public.nexloot_cons as c (guild, spec, at, by_name, slots, updated_at)
    values (p_guild, p_spec, a, who, sl, now())
    on conflict (guild, spec) do update set at = excluded.at, by_name = excluded.by_name, slots = excluded.slots, updated_at = now();
  return jsonb_strip_nulls(jsonb_build_object('at', a, 'by', who, 'slots', sl));
end $function$;
revoke all on function public.nexloot_cons_set(p_guild text, p_spec text, p_slots jsonb, p_base bigint) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_cons_set(p_guild text, p_spec text, p_slots jsonb, p_base bigint) to authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_cons_skip_set(p_guild text, p_pulls jsonb, p_on boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare me public.nexloot_users; x jsonb; n integer := 0; who text;
begin
  me := public.nexloot_need_officer(p_guild);
  who := left(coalesce(me.name, 'Offizier'), 64);
  if p_pulls is null or jsonb_typeof(p_pulls) <> 'array' or jsonb_array_length(p_pulls) not between 1 and 20 then
    raise exception 'NexLoot: 1 bis 20 Bosskämpfe angeben' using errcode = '22023';
  end if;
  for x in select v from jsonb_array_elements(p_pulls) as a(v) loop
    if jsonb_typeof(x) <> 'array' or jsonb_typeof(x -> 0) <> 'number' or jsonb_typeof(x -> 1) <> 'number'
       or (x ->> 0)::numeric <= 0 or (x ->> 0)::numeric > 4102444800 or (x ->> 1)::numeric < 0 or (x ->> 1)::numeric > 2147483647 then
      raise exception 'NexLoot: Bosskampf als [Zeit, Encounter-ID] angeben' using errcode = '22023';
    end if;
    if coalesce(p_on, false) then
      insert into public.nexloot_cons_skip (guild, t, e, set_by) values (p_guild, round((x ->> 0)::numeric)::bigint, round((x ->> 1)::numeric)::integer, who)
        on conflict (guild, t, e) do update set set_by = excluded.set_by, at = now();
    else
      delete from public.nexloot_cons_skip k where k.guild = p_guild and k.t = round((x ->> 0)::numeric)::bigint
        and k.e = round((x ->> 1)::numeric)::integer;
    end if;
    n := n + 1;
  end loop;
  return jsonb_build_object('on', coalesce(p_on, false), 'n', n, 'by', who);
end $function$;
revoke all on function public.nexloot_cons_skip_set(p_guild text, p_pulls jsonb, p_on boolean) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_cons_skip_set(p_guild text, p_pulls jsonb, p_on boolean) to authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_cons_slots(v jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select coalesce((select jsonb_agg(x) from (
    select e as x from jsonb_array_elements_text(case when jsonb_typeof(v) = 'array' then v else '[]'::jsonb end) e
     where e ~ '^[FESWOJA]\|[^|]{0,60}\|[^|]{0,60}\|[0-9]{0,9}$' limit 30) s), '[]'::jsonb)
$function$;
revoke all on function public.nexloot_cons_slots(v jsonb) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_cons_slots(v jsonb) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_cons_viewer(p_guild text)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare did text;
begin
  if session_user <> 'authenticator' then return 'officer'; end if;
  if coalesce(nullif(current_setting('request.jwt.claim.role', true), ''),
              nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'role') = 'service_role' then return 'officer'; end if;
  did := public.nexloot_viewer_did();
  if did is null then return null; end if;
  if exists (select 1 from public.nexloot_users u where u.guild = p_guild and u.discord_id = did and u.role = 'officer') then
    return 'officer';
  end if;
  -- Mitglied: mit Discord angemeldet und ein bestätigter Charakter in der Gilde (auch wenn die Webapp sonst für alle offen ist)
  if exists (select 1 from public.nexloot_links l join public.nexloot_members m on m.guild = l.guild and m.name = l.char_name
              where l.guild = p_guild and l.discord_id = did and l.ok and m.in_guild) then
    return 'member';
  end if;
  return null;
end $function$;
revoke all on function public.nexloot_cons_viewer(p_guild text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_cons_viewer(p_guild text) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_dc_emojis_of(p_guild text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((select value from public.nexloot_settings where guild = p_guild and key = 'dc_emojis'), '{}'::jsonb)
$function$;
revoke all on function public.nexloot_dc_emojis_of(p_guild text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_dc_emojis_of(p_guild text) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_dc_emojis_set(p_guild text, p_map jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  me public.nexloot_users;
  m jsonb := '{}'::jsonb;
  old jsonb;
  e record;
  v text;
  n int := 0;
  now_s bigint := (extract(epoch from now()))::bigint;
begin
  me := public.nexloot_need_officer(p_guild);
  if p_map is null or jsonb_typeof(p_map) <> 'object' then raise exception 'NexLoot: ungültige Klassen-Symbole'; end if;
  for e in select x.key, x.value from jsonb_each(p_map) x loop
    if e.key not in ('WARRIOR', 'PALADIN', 'HUNTER', 'ROGUE', 'PRIEST', 'SHAMAN', 'MAGE', 'WARLOCK', 'DRUID',
                     'DEATHKNIGHT', 'MONK', 'DEMONHUNTER', 'EVOKER') then
      raise exception 'NexLoot: unbekannte Klasse %', left(e.key, 20);
    end if;
    continue when jsonb_typeof(e.value) = 'null';
    if jsonb_typeof(e.value) <> 'string' then raise exception 'NexLoot: ungültiges Symbol bei %', e.key; end if;
    v := btrim(e.value #>> '{}');
    continue when v = '';
    if v !~ '^<a?:[A-Za-z0-9_]{2,32}:[0-9]{15,25}>$' then
      raise exception 'NexLoot: ungültiges Symbol bei % (Emoji-Code wie <:Name:123456789012345678>)', e.key;
    end if;
    m := m || jsonb_build_object(e.key, v);
  end loop;
  old := public.nexloot_dc_emojis_of(p_guild);
  insert into public.nexloot_settings (guild, key, value, updated_by, updated_at) values (p_guild, 'dc_emojis', m, me.name, now())
    on conflict (guild, key) do update set value = excluded.value, updated_by = excluded.updated_by, updated_at = excluded.updated_at;
  if m is distinct from old then
    update public.nexloot_setups set dc_rev = 0
     where guild = p_guild and status = 'published' and dc_msg is not null and (starts_at is null or starts_at > now_s - 6 * 3600);
    get diagnostics n = row_count;
  end if;
  return jsonb_build_object('ok', true, 'emojis', m, 'redo', n);
end $function$;
revoke all on function public.nexloot_dc_emojis_set(p_guild text, p_map jsonb) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_dc_emojis_set(p_guild text, p_map jsonb) to authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_decay(p_now timestamp with time zone DEFAULT now())
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  pct    constant int := 10;      -- Prozent pro Woche
  r      record;
  e      record;
  b      bigint;
  last   bigint;
  n      int;
  i      int;
  v      bigint;
  d      jsonb;
  c      jsonb;
  why    text;
  newrev bigint;
  cnt    int := 0;
begin
  b := public.nexloot_decay_boundary(p_now);
  for r in select guild, rev, data from public.nexloot_state order by guild for update loop
    d := r.data;
    if jsonb_typeof(d->'coins') is distinct from 'object' then continue; end if;
    last := coalesce(floor((d->>'lastDecay')::numeric), 0)::bigint;
    if last <= 0 then
      -- noch nie ein Verfall: nur den Stichtag merken (wie das Addon beim ersten Start)
      d := d || jsonb_build_object('lastDecay', b);
    else
      if b - last < 302400 then continue; end if;          -- diese Woche schon erledigt
      n := greatest(1, round((b - last) / 604800.0)::int);  -- Wochen seit dem letzten Verfall
      c := '{}'::jsonb;
      for e in select key, value from jsonb_each(d->'coins') loop
        if jsonb_typeof(e.value) <> 'number' then continue; end if;
        v := floor((e.value #>> '{}')::numeric)::bigint;
        if v > 0 then
          for i in 1..n loop v := (v * (100 - pct)) / 100; end loop;
        end if;
        c := c || jsonb_build_object(e.key, v);
      end loop;
      why := '-' || pct || '%' || case when n > 1 then ' (' || n || ' Wochen)' else '' end;
      d := d || jsonb_build_object(
        'coins', c,
        'history', coalesce(d->'history', '[]'::jsonb) || jsonb_build_array(jsonb_build_object(
          't', extract(epoch from p_now)::bigint, 'name', '*', 'id', 0, 'cost', 0, 'key', 'V', 'why', why)),
        'lastDecay', b);
    end if;
    newrev := r.rev + 1;
    d := d || jsonb_build_object('rev', newrev);
    update public.nexloot_state
       set rev = newrev, data = d, updated_at = now(), updated_by = 'Datenbank (Verfall)'
     where guild = r.guild;
    insert into public.nexloot_snapshots (guild, rev, data, created_by) values (r.guild, newrev, d, 'Datenbank (Verfall)');
    delete from public.nexloot_snapshots
      where guild = r.guild and id < (select min(id) from (select id from public.nexloot_snapshots
        where guild = r.guild order by id desc limit 300) k);
    cnt := cnt + 1;
  end loop;
  return cnt;
end $function$;
revoke all on function public.nexloot_decay(p_now timestamp with time zone) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_decay(p_now timestamp with time zone) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_decay_boundary(p_now timestamp with time zone DEFAULT now())
 RETURNS bigint
 LANGUAGE plpgsql
 STABLE
AS $function$
declare loc timestamp; d timestamp;
begin
  loc := p_now at time zone 'Europe/Berlin';
  d := date_trunc('day', loc)
       - ((extract(isodow from loc)::int - 3 + 7) % 7) * interval '1 day'  -- Mittwoch = 3
       + interval '5 hours 30 minutes';
  if d > loc then d := d - interval '7 days'; end if;
  return extract(epoch from (d at time zone 'Europe/Berlin'))::bigint;
end $function$;
revoke all on function public.nexloot_decay_boundary(p_now timestamp with time zone) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_decay_boundary(p_now timestamp with time zone) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_extras(p_guild text, p_items jsonb, p_classes jsonb, p_sessions jsonb, p_secret text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  perform public.nexloot_check(p_guild, p_secret);
  update public.nexloot_state set data = data
      || jsonb_build_object('items', coalesce(data->'items', '{}'::jsonb) || coalesce(p_items, '{}'::jsonb))
      || jsonb_build_object('classes', coalesce(data->'classes', '{}'::jsonb) || coalesce(p_classes, '{}'::jsonb))
      || case when p_sessions is null then '{}'::jsonb else jsonb_build_object('sessions', p_sessions) end,
    updated_at = now()
  where guild = p_guild;
  return jsonb_build_object('ok', found);
end $function$;
revoke all on function public.nexloot_extras(p_guild text, p_items jsonb, p_classes jsonb, p_sessions jsonb, p_secret text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_extras(p_guild text, p_items jsonb, p_classes jsonb, p_sessions jsonb, p_secret text) to anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_fix_fav(p_guild text, p_did text)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  update public.nexloot_links set fav = true
   where guild = p_guild and discord_id = p_did
     and not exists (select 1 from public.nexloot_links x where x.guild = p_guild and x.discord_id = p_did and x.fav)
     and char_name = (select min(y.char_name) from public.nexloot_links y where y.guild = p_guild and y.discord_id = p_did)
$function$;
revoke all on function public.nexloot_fix_fav(p_guild text, p_did text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_fix_fav(p_guild text, p_did text) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_gear(p_guild text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin -- nexloot-schutz:gilde (nexloot_zugang.sql): Webapp nur für Mitglieder
  perform public.nexloot_view_need_pub($1);
  return public.nexloot_gear__offen($1);
end $function$;
revoke all on function public.nexloot_gear(p_guild text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_gear(p_guild text) to anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_gear__offen(p_guild text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
  select jsonb_build_object(
    'g', coalesce((
      select jsonb_agg(jsonb_build_object('n', g.name, 'at', g.at, 'v', g.seen, 'l', g.items) order by g.name)
        from public.nexloot_gear g
       where g.guild = p_guild and g.items <> ''
         and not exists (select 1 from public.nexloot_members m where m.guild = g.guild and m.name = g.name and not m.in_guild)
    ), '[]'::jsonb),
    'names', coalesce((
      select jsonb_object_agg(x.lang, x.m) from (
        select n.lang, jsonb_object_agg(n.id, n.name) as m
          from public.nexloot_gear_names n where n.guild = p_guild group by n.lang
      ) x
    ), '{}'::jsonb)
  );
$function$;
revoke all on function public.nexloot_gear__offen(p_guild text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_gear__offen(p_guild text) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_gear_put(p_guild text, p_items jsonb, p_names jsonb, p_lang text, p_by text, p_secret text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  x    jsonb;
  nm   text;
  t    bigint;
  v    bigint;
  l    text;
  hh   text;
  lg   text;
  n    int := 0;
  k    int := 0;
  c    int;
  upby text := left(coalesce(p_by, ''), 64);
begin
  perform public.nexloot_check(p_guild, p_secret);
  if p_items is not null and jsonb_typeof(p_items) = 'array' then
    if jsonb_array_length(p_items) > 2000 then raise exception 'NexLoot: zu viele Listen auf einmal'; end if;
    for x in select value from jsonb_array_elements(p_items) loop
      if jsonb_typeof(x) <> 'object' then continue; end if;
      nm := btrim(coalesce(x->>'n', ''));
      t  := case when (x->>'at') ~ '^\d{1,12}$' then (x->>'at')::bigint end;
      v  := case when (x->>'v') ~ '^\d{1,12}$' then (x->>'v')::bigint else 0 end;
      l  := coalesce(x->>'l', '');
      if nm = '' or length(nm) > 64 or t is null or t < 1 then continue; end if;
      if length(l) > 2000 or l !~ '^\d{1,2}:\d{1,9}:\d{1,7}:\d{1,4}:\d(:-?\d{1,7})?(,\d{1,2}:\d{1,9}:\d{1,7}:\d{1,4}:\d(:-?\d{1,7})?){0,18}$' then continue; end if;
      hh := left(coalesce(x->>'h', ''), 16);
      insert into public.nexloot_gear as r (guild, name, at, seen, h, items, up_by, up_at)
        values (p_guild, nm, t, greatest(v, 0), hh, l, upby, (extract(epoch from now()))::bigint)
      on conflict (guild, name) do update
        set at = excluded.at, h = excluded.h, items = excluded.items, seen = greatest(r.seen, excluded.seen),
            up_by = excluded.up_by, up_at = excluded.up_at
        where excluded.at > r.at or (excluded.at = r.at and (excluded.items <> r.items or excluded.seen > r.seen));
      get diagnostics c = row_count;
      n := n + c;
    end loop;
  end if;
  lg := coalesce(nullif(btrim(coalesce(p_lang, '')), ''), 'enUS');
  if lg !~ '^[a-z]{2}[A-Z]{2}$' then lg := 'enUS'; end if;
  if p_names is not null and jsonb_typeof(p_names) = 'object' then
    with w as (
      select e.key as id, left(btrim(e.value #>> '{}'), 120) as nm
        from jsonb_each(p_names) e
       where e.key ~ '^[ie][0-9]{1,9}$' and jsonb_typeof(e.value) = 'string' and btrim(e.value #>> '{}') <> ''
       limit 20000
    ), u as (
      insert into public.nexloot_gear_names as r (guild, id, lang, name)
        select p_guild, w.id, lg, w.nm from w
      on conflict (guild, id, lang) do update set name = excluded.name where r.name <> excluded.name
      returning 1
    )
    select count(*) into k from u;
  end if;
  return jsonb_build_object('ok', true, 'items', n, 'names', k);
end $function$;
revoke all on function public.nexloot_gear_put(p_guild text, p_items jsonb, p_names jsonb, p_lang text, p_by text, p_secret text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_gear_put(p_guild text, p_items jsonb, p_names jsonb, p_lang text, p_by text, p_secret text) to anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_guard_apply()
 RETURNS text
 LANGUAGE plpgsql
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  f record;
  t text;
  pol record;
  args text;
  kind text;
  body text;
  vf text;
  nf int := 0;
  nt int := 0;
begin
  for f in select p.oid, p.proname::text as fn, pg_get_function_arguments(p.oid) as params,
                  pg_get_function_identity_arguments(p.oid) as sig, pg_get_function_result(p.oid) as res,
                  p.provolatile, p.pronargs, p.prosrc
             from pg_proc p join pg_namespace s on s.oid = p.pronamespace
            where s.nspname = 'public' and p.proname = any (public.nexloot_guard_names()) loop
    kind := public.nexloot_guard_kind(f.fn);
    if f.prosrc like ('%nexloot-schutz:' || kind || '%') then continue; end if;                 -- schon richtig geschützt
    if f.res <> 'jsonb' or f.pronargs < 1 then
      raise warning 'NexLoot: % (%) nicht geschützt - unerwartete Form', f.fn, f.sig;
      continue;
    end if;
    select string_agg('$' || i, ', ' order by i) into args from generate_series(1, f.pronargs) i;
    body := format('returns jsonb language plpgsql %s security definer set search_path = public, extensions as $w$' || chr(10) ||
                   'begin -- nexloot-schutz:%s (nexloot_zugang.sql): Webapp nur für Mitglieder' || chr(10) ||
                   '  perform public.%I($1);' || chr(10) ||
                   '  return public.%I(%s);' || chr(10) || 'end $w$',
                   case when f.provolatile = 'v' then 'volatile' else 'stable' end, kind,
                   case kind when 'gilde' then 'nexloot_view_need_pub' else 'nexloot_view_need' end, f.fn || '__offen', args);
    if f.prosrc like '%nexloot-schutz%' then
      -- schon eine Schutz-Fassung (ältere Art, z. B. aus 0.52): nur die Prüfung erneuern, <Name>__offen bleibt
      execute format('create or replace function public.%I(%s) ', f.fn, f.params) || body;
    else
      execute format('drop function if exists public.%I(%s)', f.fn || '__offen', f.sig);
      execute format('alter function public.%I(%s) rename to %I', f.fn, f.sig, f.fn || '__offen');
      execute format('revoke all on function public.%I(%s) from public, anon, authenticated', f.fn || '__offen', f.sig);
      execute format('create function public.%I(%s) ', f.fn, f.params) || body;
      execute format('revoke all on function public.%I(%s) from public', f.fn, f.sig);
      execute format('grant execute on function public.%I(%s) to anon, authenticated', f.fn, f.sig);
    end if;
    nf := nf + 1;
  end loop;
  foreach t in array public.nexloot_guard_tables() loop
    if to_regclass('public.' || t) is null then continue; end if;
    vf := public.nexloot_guard_view(t);
    if not exists (select 1 from pg_policies x where x.schemaname = 'public' and x.tablename = t and x.cmd in ('SELECT', 'ALL')
                     and coalesce(x.qual, '') not like ('%' || vf || '()%'))
       and exists (select 1 from pg_policies x where x.schemaname = 'public' and x.tablename = t and x.cmd = 'SELECT') then
      continue;                                                                                  -- schon richtig geschützt
    end if;
    for pol in select x.policyname from pg_policies x where x.schemaname = 'public' and x.tablename = t and x.cmd in ('SELECT', 'ALL') loop
      execute format('drop policy if exists %I on public.%I', pol.policyname, t);
    end loop;
    execute format('create policy "nexloot lesen" on public.%I for select to anon, authenticated '
                   'using (guild = any ((select public.%I())::text[]))', t, vf);
    nt := nt + 1;
  end loop;
  return format('%s Funktionen und %s Tabellen neu geschützt', nf, nt);
end $function$;
revoke all on function public.nexloot_guard_apply() from public, anon, authenticated, service_role;
grant execute on function public.nexloot_guard_apply() to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_guard_kind(p_name text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select case when p_name in ('nexloot_gear', 'nexloot_recipes', 'nexloot_members', 'nexloot_milestones',
                              'nexloot_gear_names', 'nexloot_recipe_names') then 'gilde' else 'mitglieder' end
$function$;
revoke all on function public.nexloot_guard_kind(p_name text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_guard_kind(p_name text) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_guard_names()
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select array['nexloot_gear', 'nexloot_raid_buffs', 'nexloot_prio_list', 'nexloot_setups', 'nexloot_setups_live',
               'nexloot_setups_past', 'nexloot_twinks', 'nexloot_recipes']
$function$;
revoke all on function public.nexloot_guard_names() from public, anon, authenticated, service_role;
grant execute on function public.nexloot_guard_names() to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_guard_status()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  miss text[] := '{}';
  f record;
  t text;
  src text;
begin
  -- nexloot-0.52.1: Gilde/Berufe (Art „gilde“) und alles andere (Art „mitglieder“) getrennt
  for f in select p.proname::text as fn, p.prosrc from pg_proc p join pg_namespace s on s.oid = p.pronamespace
            where s.nspname = 'public' and p.proname = any (public.nexloot_guard_names()) loop
    if f.prosrc not like ('%nexloot-schutz:' || public.nexloot_guard_kind(f.fn) || '%') then miss := miss || f.fn; end if;
  end loop;
  foreach t in array public.nexloot_guard_tables() loop
    if to_regclass('public.' || t) is null then continue; end if;
    if exists (select 1 from pg_policies p where p.schemaname = 'public' and p.tablename = t and p.cmd in ('SELECT', 'ALL')
                 and coalesce(p.qual, '') not like ('%' || public.nexloot_guard_view(t) || '()%')) then miss := miss || t; end if;
  end loop;
  for f in select * from (values ('nexloot_check', 'text,text'), ('nexloot_claim', 'text,text,boolean'), ('nexloot_me_json', 'text,public.nexloot_users'),
      ('nexloot_link_set', 'text,text,text,text,boolean'), ('nexloot_admin', 'text'), ('nexloot_prio_set', 'text,text,jsonb,jsonb,jsonb')) as v(fn, sig) loop
    if to_regprocedure('public.' || f.fn || '(' || f.sig || ')') is null then continue; end if;
    select p.prosrc into src from pg_proc p where p.oid = to_regprocedure('public.' || f.fn || '(' || f.sig || ')');
    if src not like '%nexloot-0.52%' then miss := miss || f.fn; end if;
  end loop;
  return jsonb_build_object('ok', cardinality(miss) = 0, 'missing', to_jsonb(miss));
end $function$;
revoke all on function public.nexloot_guard_status() from public, anon, authenticated, service_role;
grant execute on function public.nexloot_guard_status() to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_guard_tables()
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select array['nexloot_state', 'nexloot_members', 'nexloot_milestones', 'nexloot_gear', 'nexloot_gear_names',
               'nexloot_recipes', 'nexloot_recipe_names']
$function$;
revoke all on function public.nexloot_guard_tables() from public, anon, authenticated, service_role;
grant execute on function public.nexloot_guard_tables() to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_guard_view(p_table text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select case public.nexloot_guard_kind(p_table) when 'gilde' then 'nexloot_view_guilds_pub' else 'nexloot_view_guilds' end
$function$;
revoke all on function public.nexloot_guard_view(p_table text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_guard_view(p_table text) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_hidden_ranks(p_guild text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin -- nexloot-schutz:mitglieder (nexloot_zugang.sql): Webapp nur für Mitglieder
  perform public.nexloot_view_need($1);
  return public.nexloot_hidden_ranks__offen($1);
end $function$;
revoke all on function public.nexloot_hidden_ranks(p_guild text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_hidden_ranks(p_guild text) to anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_hidden_ranks__offen(p_guild text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select (select s.value from public.nexloot_settings s where s.guild = p_guild and s.key = 'hidden_ranks')
$function$;
revoke all on function public.nexloot_hidden_ranks__offen(p_guild text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_hidden_ranks__offen(p_guild text) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_hidden_ranks_set(p_guild text, p_ranks jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  me public.nexloot_users;
  v jsonb;
begin
  me := public.nexloot_need_officer(p_guild);
  if p_ranks is null or jsonb_typeof(p_ranks) <> 'array' or jsonb_array_length(p_ranks) > 20
     or exists (select 1 from jsonb_array_elements(p_ranks) e where jsonb_typeof(e) <> 'string' or length(btrim(e #>> '{}')) not between 1 and 40) then
    raise exception 'NexLoot: ungültige Rang-Liste';
  end if;
  select jsonb_build_object('ranks', coalesce(jsonb_agg(x.r order by x.pos), '[]'::jsonb)) into v
    from (select btrim(t.r) as r, min(t.pos) as pos from jsonb_array_elements_text(p_ranks) with ordinality as t(r, pos) group by btrim(t.r)) x;
  insert into public.nexloot_settings (guild, key, value, updated_by, updated_at)
    values (p_guild, 'hidden_ranks', v, me.name, now())
    on conflict (guild, key) do update set value = excluded.value, updated_by = excluded.updated_by, updated_at = now();
  return v;
end $function$;
revoke all on function public.nexloot_hidden_ranks_set(p_guild text, p_ranks jsonb) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_hidden_ranks_set(p_guild text, p_ranks jsonb) to authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_is_officer(p_guild text, p_did text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ select exists (select 1 from public.nexloot_users where guild = p_guild and discord_id = p_did and role = 'officer') $function$;
revoke all on function public.nexloot_is_officer(p_guild text, p_did text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_is_officer(p_guild text, p_did text) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_item_boss_set(p_guild text, p_item bigint, p_e integer, p_n text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare me public.nexloot_users; v jsonb; n text := left(btrim(coalesce(p_n, '')), 60);
begin
  me := public.nexloot_need_officer(p_guild);
  if p_item is null or p_item <= 0 or p_item > 99999999 then raise exception 'NexLoot: ungültiges Item'; end if;
  if p_e is not null and (p_e < 0 or p_e > 99999999 or (p_e = 0 and n = '')) then raise exception 'NexLoot: ungültiger Boss'; end if;
  if n ~ '[[:cntrl:]]' then raise exception 'NexLoot: ungültiger Boss'; end if;
  select s.value into v from public.nexloot_settings s where s.guild = p_guild and s.key = 'item_boss' for update;
  v := coalesce(v, '{}'::jsonb) - p_item::text;
  if p_e is not null then
    if (select count(*) from jsonb_object_keys(v)) >= 2000 then raise exception 'NexLoot: höchstens 2000 Zuordnungen'; end if;
    v := v || jsonb_build_object(p_item::text, jsonb_build_object('e', p_e, 'n', n));
  end if;
  insert into public.nexloot_settings (guild, key, value, updated_by, updated_at) values (p_guild, 'item_boss', v, me.name, now())
    on conflict (guild, key) do update set value = excluded.value, updated_by = excluded.updated_by, updated_at = now();
  return v;
end $function$;
revoke all on function public.nexloot_item_boss_set(p_guild text, p_item bigint, p_e integer, p_n text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_item_boss_set(p_guild text, p_item bigint, p_e integer, p_n text) to authenticated, service_role;

-- ---- Funktionen 2/4
set check_function_bodies = off;
set client_min_messages = warning;
CREATE OR REPLACE FUNCTION public.nexloot_key_create(p_guild text, p_name text, p_discord_id text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  me public.nexloot_users;
  nm text := left(btrim(coalesce(p_name, '')), 64);
  did text := nullif(btrim(coalesce(p_discord_id, '')), '');
  k text;
  kid bigint;
begin
  me := public.nexloot_need_officer(p_guild);
  if nm = '' then raise exception 'NexLoot: Für wen ist der Zugang? (Name fehlt)'; end if;
  if did is not null and not exists (select 1 from public.nexloot_users where guild = p_guild and discord_id = did) then
    raise exception 'NexLoot: unbekanntes Discord-Konto';
  end if;
  if (select count(*) from public.nexloot_keys where guild = p_guild and revoked_at is null) >= 50 then
    raise exception 'NexLoot: höchstens 50 Zugänge';
  end if;
  k := 'nlk1.' || translate(encode(extensions.gen_random_bytes(24), 'base64'), '+/=', '-_');
  insert into public.nexloot_keys (guild, name, discord_id, key_hash, hint, created_by)
    values (p_guild, nm, did, encode(extensions.digest(k, 'sha256'), 'hex'), right(k, 4), left(coalesce(me.name, 'Offizier'), 64))
    returning id into kid;
  return jsonb_build_object('id', kid, 'name', nm, 'key', k);
end $function$;
revoke all on function public.nexloot_key_create(p_guild text, p_name text, p_discord_id text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_key_create(p_guild text, p_name text, p_discord_id text) to authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_key_ok(p_guild text, p_key text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare k record;
begin
  select id, used_at into k from public.nexloot_keys
   where guild = p_guild and key_hash = encode(extensions.digest(p_key, 'sha256'), 'hex') and revoked_at is null;
  if not found then return false; end if;
  if k.used_at is null or k.used_at < now() - interval '2 minutes' then
    update public.nexloot_keys set used_at = now() where id = k.id;
  end if;
  return true;
end $function$;
revoke all on function public.nexloot_key_ok(p_guild text, p_key text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_key_ok(p_guild text, p_key text) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_key_revoke(p_guild text, p_id bigint, p_demote boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  me public.nexloot_users;
  did text;
begin
  me := public.nexloot_need_officer(p_guild);
  update public.nexloot_keys set revoked_at = now(), revoked_by = left(coalesce(me.name, 'Offizier'), 64)
   where guild = p_guild and id = p_id and revoked_at is null returning discord_id into did;
  if not found then raise exception 'NexLoot: Zugang nicht gefunden oder schon gesperrt'; end if;
  if coalesce(p_demote, false) and did is not null and did <> me.discord_id then
    update public.nexloot_users set role = 'member' where guild = p_guild and discord_id = did;
  end if;
  return public.nexloot_access(p_guild);
end $function$;
revoke all on function public.nexloot_key_revoke(p_guild text, p_id bigint, p_demote boolean) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_key_revoke(p_guild text, p_id bigint, p_demote boolean) to authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_known_char(p_guild text, p_char text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from public.nexloot_members where guild = p_guild and name = p_char)
      or exists (select 1 from public.nexloot_state where guild = p_guild and data->'coins' ? p_char)
$function$;
revoke all on function public.nexloot_known_char(p_guild text, p_char text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_known_char(p_guild text, p_char text) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_link_codes(p_guild text, p_codes jsonb, p_secret text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  x jsonb;
  nm text;
  c text;
  done text[] := '{}';
begin
  perform public.nexloot_check(p_guild, p_secret);
  if p_codes is null or jsonb_typeof(p_codes) <> 'array' or jsonb_array_length(p_codes) > 200 then raise exception 'NexLoot: ungültige Daten'; end if;
  for x in select value from jsonb_array_elements(p_codes) loop
    if jsonb_typeof(x) <> 'object' then continue; end if;
    nm := left(btrim(coalesce(x->>'n', '')), 64);
    c := regexp_replace(coalesce(x->>'c', ''), '\D', '', 'g');
    if nm = '' or c !~ '^\d{6}$' then continue; end if;
    update public.nexloot_links set ok = true, ok_by = 'Code im Spiel', ok_at = now(), code = null, code_at = null
     where guild = p_guild and char_name = nm and not ok and code = c and code_at > now() - interval '7 days';
    if found then done := done || nm; end if;
  end loop;
  return jsonb_build_object('ok', true, 'done', to_jsonb(done));
end $function$;
revoke all on function public.nexloot_link_codes(p_guild text, p_codes jsonb, p_secret text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_link_codes(p_guild text, p_codes jsonb, p_secret text) to anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_link_ok(p_guild text, p_chars jsonb, p_ok boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  me public.nexloot_users;
  names text[];
  r record;
begin
  me := public.nexloot_need_officer(p_guild);
  if p_chars is not null and jsonb_typeof(p_chars) = 'array' and jsonb_array_length(p_chars) > 0 then
    names := array(select jsonb_array_elements_text(p_chars));
  end if;
  if coalesce(p_ok, false) then
    update public.nexloot_links set ok = true, ok_by = left(coalesce(me.name, 'Offizier'), 64), ok_at = now(), code = null, code_at = null
     where guild = p_guild and not ok and (names is null or char_name = any(names));
  else
    if names is null then raise exception 'NexLoot: welche Verknüpfungen ablehnen?'; end if;
    for r in delete from public.nexloot_links where guild = p_guild and not ok and char_name = any(names) returning discord_id loop
      perform public.nexloot_fix_fav(p_guild, r.discord_id);
    end loop;
  end if;
  return public.nexloot_admin(p_guild);
end $function$;
revoke all on function public.nexloot_link_ok(p_guild text, p_chars jsonb, p_ok boolean) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_link_ok(p_guild text, p_chars jsonb, p_ok boolean) to authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_link_set(p_guild text, p_char text, p_discord_id text, p_discord_name text, p_fav boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  me public.nexloot_users;
  ch text := btrim(coalesce(p_char, ''));
  did text := btrim(coalesce(p_discord_id, ''));
  prev text;
begin
  -- nexloot-0.52
  me := public.nexloot_need_officer(p_guild);
  if ch = '' or length(ch) > 64 then raise exception 'NexLoot: ungültiger Charakter'; end if;
  select discord_id into prev from public.nexloot_links where guild = p_guild and char_name = ch for update;
  if did = '' then
    delete from public.nexloot_links where guild = p_guild and char_name = ch;
    if prev is not null then perform public.nexloot_fix_fav(p_guild, prev); end if;
    return public.nexloot_admin(p_guild);
  end if;
  if did !~ '^\d{15,22}$' then raise exception 'NexLoot: ungültige Discord-ID (nur Ziffern)'; end if;
  if not public.nexloot_known_char(p_guild, ch) then raise exception 'NexLoot: Charakter % ist nicht in der Gilde', ch; end if;
  insert into public.nexloot_users (guild, discord_id, name)
    values (p_guild, did, nullif(left(btrim(coalesce(p_discord_name, '')), 64), ''))
    on conflict (guild, discord_id) do update
      set name = coalesce(public.nexloot_users.name, excluded.name);
  insert into public.nexloot_links (guild, char_name, discord_id, fav, set_by, ok, ok_by, ok_at, code, code_at)
    values (p_guild, ch, did, coalesce(p_fav, false), left(coalesce(me.name, 'Offizier'), 64), true, left(coalesce(me.name, 'Offizier'), 64), now(), null, null)
    on conflict (guild, char_name) do update
      set discord_id = excluded.discord_id, fav = excluded.fav, set_by = excluded.set_by, at = now(),
          ok = true, ok_by = excluded.ok_by, ok_at = now(), code = null, code_at = null;
  if coalesce(p_fav, false) or (select count(*) from public.nexloot_links where guild = p_guild and discord_id = did) = 1 then
    update public.nexloot_links set fav = (char_name = ch) where guild = p_guild and discord_id = did;
  end if;
  perform public.nexloot_fix_fav(p_guild, did);
  if prev is not null and prev <> did then perform public.nexloot_fix_fav(p_guild, prev); end if; -- dem bisherigen Besitzer einen Favoriten lassen
  return public.nexloot_admin(p_guild);
end $function$;
revoke all on function public.nexloot_link_set(p_guild text, p_char text, p_discord_id text, p_discord_name text, p_fav boolean) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_link_set(p_guild text, p_char text, p_discord_id text, p_discord_name text, p_fav boolean) to authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_me(p_guild text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare u public.nexloot_users;
begin
  u := public.nexloot_touch(p_guild);
  return public.nexloot_me_json(p_guild, u);
end $function$;
revoke all on function public.nexloot_me(p_guild text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_me(p_guild text) to authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_me_json(p_guild text, u nexloot_users)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  -- nexloot-0.52: ok = bestätigt; offene Verknüpfungen mit Code für /nex code (sieht nur der Besitzer)
  select jsonb_build_object('discord_id', u.discord_id, 'name', u.name, 'avatar', u.avatar, 'role', u.role,
    'members_only', public.nexloot_members_only(p_guild),
    'chars', coalesce((select jsonb_agg(jsonb_build_object('char', l.char_name, 'fav', l.fav, 'set_by', l.set_by, 'ok', l.ok,
                                        'in_guild', coalesce(m.in_guild, false),
                                        'code', case when not l.ok and l.code_at > now() - interval '7 days' then l.code end,
                                        'code_until', case when not l.ok and l.code_at > now() - interval '7 days'
                                                           then extract(epoch from l.code_at + interval '7 days')::bigint end)
                                        order by l.fav desc, l.char_name)
                       from public.nexloot_links l
                       left join public.nexloot_members m on m.guild = l.guild and m.name = l.char_name
                      where l.guild = p_guild and l.discord_id = u.discord_id), '[]'::jsonb))
$function$;
revoke all on function public.nexloot_me_json(p_guild text, u nexloot_users) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_me_json(p_guild text, u nexloot_users) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_members_only(p_guild text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((select (value #>> '{}')::boolean from public.nexloot_settings
                    where guild = p_guild and key = 'members_only' and jsonb_typeof(value) = 'boolean'), false)
$function$;
revoke all on function public.nexloot_members_only(p_guild text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_members_only(p_guild text) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_meta_add(p_guild text, p_joined jsonb, p_moved jsonb, p_secret text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  cj jsonb;
  cm jsonb;
  rj jsonb;
  rm jsonb;
  k text;
  v jsonb;
  o jsonb;
  t bigint;
  n int := 0;
begin
  perform public.nexloot_check(p_guild, p_secret);
  if (p_joined is not null and jsonb_typeof(p_joined) <> 'object') or (p_moved is not null and jsonb_typeof(p_moved) <> 'object')
     or (select count(*) from jsonb_object_keys(coalesce(p_joined, '{}'::jsonb))) > 2000
     or (select count(*) from jsonb_object_keys(coalesce(p_moved, '{}'::jsonb))) > 500 then
    raise exception 'NexLoot: ungültige Daten';
  end if;
  select data->'joined', data->'moved' into cj, cm from public.nexloot_state where guild = p_guild for update;
  if not found then return jsonb_build_object('ok', false, 'n', 0); end if;
  if cj is null or jsonb_typeof(cj) <> 'object' then cj := '{}'::jsonb; end if;
  if cm is null or jsonb_typeof(cm) <> 'object' then cm := '{}'::jsonb; end if;
  rj := cj;
  rm := cm;
  for k, v in select key, value from jsonb_each(coalesce(p_joined, '{}'::jsonb)) loop
    if jsonb_typeof(v) <> 'number' or length(k) < 2 or length(k) > 64 then continue; end if;
    t := floor((v #>> '{}')::numeric)::bigint;
    if t is null or t <= 0 then continue; end if;
    if coalesce(jsonb_typeof(rj->k), '') = 'number' and (rj->>k)::numeric <= t then continue; end if;
    rj := rj || jsonb_build_object(k, t);
    n := n + 1;
  end loop;
  for k, v in select key, value from jsonb_each(coalesce(p_moved, '{}'::jsonb)) loop
    if jsonb_typeof(v) <> 'object' or length(k) < 2 or length(k) > 64 or coalesce(jsonb_typeof(v->'at'), '') <> 'number'
       or coalesce(jsonb_typeof(v->'to'), 'string') <> 'string' or length(coalesce(v->>'to', '')) > 64 then continue; end if;
    t := floor((v->>'at')::numeric)::bigint;
    if t is null or t <= 0 then continue; end if;
    o := rm->k;
    if coalesce(jsonb_typeof(o), '') = 'object' and coalesce(jsonb_typeof(o->'at'), '') = 'number'
       and ((o->>'at')::numeric > t or ((o->>'at')::numeric = t and coalesce(o->>'to', '') >= coalesce(v->>'to', '') collate "C")) then continue; end if;
    rm := rm || jsonb_build_object(k, jsonb_strip_nulls(jsonb_build_object('to', coalesce(v->>'to', ''), 'at', t, 'by', left(v->>'by', 64))));
    n := n + 1;
  end loop;
  if n > 0 then
    update public.nexloot_state set data = data || jsonb_build_object('joined', rj, 'moved', rm), updated_at = now() where guild = p_guild;
  end if;
  return jsonb_build_object('ok', true, 'n', n);
end $function$;
revoke all on function public.nexloot_meta_add(p_guild text, p_joined jsonb, p_moved jsonb, p_secret text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_meta_add(p_guild text, p_joined jsonb, p_moved jsonb, p_secret text) to anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_ms_claim(p_guild text, p_since bigint, p_by text, p_secret text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  res jsonb;
begin
  perform public.nexloot_check(p_guild, p_secret);
  with c as (
    update public.nexloot_milestones m
       set posted_at = (extract(epoch from now()))::bigint, posted_by = left(coalesce(p_by, ''), 64)
     where m.id in (select x.id from public.nexloot_milestones x
                     where x.guild = p_guild and x.posted_at is null and x.created >= coalesce(p_since, 0)
                     order by x.created, x.id limit 25
                     for update skip locked)
    returning m.id, m.name, m.kind, m.value, m.place, m.class, m.at
  )
  select coalesce(jsonb_agg(to_jsonb(c) order by c.at, c.id), '[]'::jsonb) into res from c;
  return res;
end $function$;
revoke all on function public.nexloot_ms_claim(p_guild text, p_since bigint, p_by text, p_secret text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_ms_claim(p_guild text, p_since bigint, p_by text, p_secret text) to anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_ms_release(p_guild text, p_ids jsonb, p_secret text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  n int;
begin
  perform public.nexloot_check(p_guild, p_secret);
  update public.nexloot_milestones set posted_at = null, posted_by = null
   where guild = p_guild and id in (select (e)::bigint from jsonb_array_elements_text(
           case when jsonb_typeof(p_ids) = 'array' then p_ids else '[]'::jsonb end) e where e ~ '^\d{1,18}$');
  get diagnostics n = row_count;
  return jsonb_build_object('ok', true, 'released', n);
end $function$;
revoke all on function public.nexloot_ms_release(p_guild text, p_ids jsonb, p_secret text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_ms_release(p_guild text, p_ids jsonb, p_secret text) to anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_my_discord(OUT did text, OUT dname text, OUT avatar text)
 RETURNS record
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  u uuid := auth.uid();
begin
  if u is null then raise exception 'NexLoot: bitte mit Discord anmelden' using errcode = '28000'; end if;
  select i.provider_id,
         left(coalesce(nullif(i.identity_data->'custom_claims'->>'global_name', ''), nullif(i.identity_data->>'full_name', ''),
                       nullif(i.identity_data->>'name', ''), 'Discord'), 64),
         left(i.identity_data->>'avatar_url', 300)
    into did, dname, avatar
    from auth.identities i where i.user_id = u and i.provider = 'discord' limit 1;
  if did is null then raise exception 'NexLoot: nur mit Discord-Anmeldung' using errcode = '28000'; end if;
end $function$;
revoke all on function public.nexloot_my_discord(OUT did text, OUT dname text, OUT avatar text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_my_discord(OUT did text, OUT dname text, OUT avatar text) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_names_ok(v jsonb, maxn integer)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select v is null or (jsonb_typeof(v) = 'array' and jsonb_array_length(v) <= maxn
    and not exists (select 1 from jsonb_array_elements(v) e where jsonb_typeof(e) <> 'string' or length(e #>> '{}') > 64))
$function$;
revoke all on function public.nexloot_names_ok(v jsonb, maxn integer) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_names_ok(v jsonb, maxn integer) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_need_officer(p_guild text)
 RETURNS nexloot_users
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare u public.nexloot_users;
begin
  u := public.nexloot_touch(p_guild);
  if u.role <> 'officer' then raise exception 'NexLoot: nur für Offiziere' using errcode = '42501'; end if;
  return u;
end $function$;
revoke all on function public.nexloot_need_officer(p_guild text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_need_officer(p_guild text) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_new_code()
 RETURNS text
 LANGUAGE sql
 SET search_path TO 'public', 'extensions'
AS $function$
  select lpad(((('x' || encode(extensions.gen_random_bytes(4), 'hex'))::bit(32)::bigint % 1000000))::text, 6, '0')
$function$;
revoke all on function public.nexloot_new_code() from public, anon, authenticated, service_role;
grant execute on function public.nexloot_new_code() to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_notify_call(p_body jsonb, p_ms integer DEFAULT 20000)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  u text := (select c.url from public.nexloot_notify_cfg c where c.id = 1);
  r http_response;
  j jsonb;
begin
  if u is null then raise exception 'NexLoot: Mitteilungen sind noch nicht eingerichtet'; end if;
  begin perform http_set_curlopt('CURLOPT_TIMEOUT_MS', p_ms::text); exception when others then null; end;
  r := http(('POST', u, array[http_header('Expect', '')], 'application/json', p_body::text)::http_request);
  begin j := r.content::jsonb; exception when others then j := null; end;
  if r.status is distinct from 200 or jsonb_typeof(j) is distinct from 'object' then
    raise exception 'NexLoot: Der Versand antwortet nicht (Fehler %)', coalesce(r.status, 0);
  end if;
  return j;
end $function$;
revoke all on function public.nexloot_notify_call(p_body jsonb, p_ms integer) from public, anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_notify_flush()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v jsonb;
  ids bigint[];
  m jsonb;
  j jsonb;
  x jsonb;
  st integer;
  did bigint;
  n integer := 0;
  i integer;
begin
  delete from public.nexloot_notify_out o where (o.sent_at is null and o.until <= now()) or o.created_at < now() - interval '3 days';
  for i in 1 .. 5 loop
    select array_agg(q.id) into ids from (select o.id from public.nexloot_notify_out o where o.sent_at is null and o.next_at <= now() order by o.id limit 60 for update skip locked) q;
    exit when ids is null;
    v := coalesce(v, public.nexloot_notify_vapid());
    exit when v is null;
    select jsonb_agg(jsonb_build_object('id', o.id, 'e', d.endpoint, 'p', d.p256dh, 'k', d.auth, 'ttl', greatest(60, floor(extract(epoch from o.until - now())))::integer,
             'd', public.nexloot_notify_msg(d.site, d.lang, o.title, o.body, o.url, o.tag)) order by o.id)
      into m from public.nexloot_notify_out o join public.nexloot_notify_dev d on d.id = o.dev_id where o.id = any (ids);
    begin
      j := public.nexloot_notify_call(jsonb_build_object('a', 'push', 'vapid', v, 'm', m));
    exception when others then
      update public.nexloot_notify_out o set tries = o.tries + 1, next_at = now() + interval '2 minutes' * (o.tries + 1) where o.id = any (ids);
      exit;
    end;
    for x in select e from jsonb_array_elements(case when jsonb_typeof(j->'r') = 'array' then j->'r' else '[]'::jsonb end) e loop
      st := coalesce((x->>'s')::integer, 0);
      select o.dev_id into did from public.nexloot_notify_out o where o.id = (x->>'id')::bigint and o.id = any (ids);
      if did is null then continue; end if;
      if st between 200 and 299 then
        update public.nexloot_notify_out set sent_at = now(), status = st where id = (x->>'id')::bigint;
        update public.nexloot_notify_dev set ok_at = now(), fails = 0 where id = did;
        n := n + 1;
      elsif st in (404, 410) then
        delete from public.nexloot_notify_dev where id = did;                        -- App gelöscht oder Mitteilungen abgeschaltet
      elsif st = 0 or st = 429 or st >= 500 then
        update public.nexloot_notify_out o set tries = o.tries + 1, status = st, next_at = now() + interval '3 minutes' * (o.tries + 1) where o.id = (x->>'id')::bigint;
      else
        update public.nexloot_notify_out set sent_at = now(), status = st where id = (x->>'id')::bigint;
        update public.nexloot_notify_dev set fails = fails + 1 where id = did;
        delete from public.nexloot_notify_dev where id = did and fails >= 8;
      end if;
    end loop;
    update public.nexloot_notify_out o set tries = o.tries + 1, next_at = now() + interval '5 minutes' where o.id = any (ids) and o.sent_at is null and o.next_at <= now(); -- (ohne Antwort)
  end loop;
  return n;
end $function$;
revoke all on function public.nexloot_notify_flush() from public, anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_notify_init(p_project text, p_site text DEFAULT NULL::text)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  u text := rtrim(p_project, '/') || '/functions/v1/nexloot-app';
  k jsonb;
  vid uuid;
begin
  if p_project !~ '^https://[A-Za-z0-9.-]+/?$' then raise exception 'NexLoot: Adresse des Projekts fehlt'; end if;
  if exists (select 1 from public.nexloot_notify_cfg) and public.nexloot_notify_vapid() is not null then
    update public.nexloot_notify_cfg set url = u, site = coalesce(p_site, site) where id = 1;
  else
    insert into public.nexloot_notify_cfg as c (id, url, pub, site) values (1, u, '-', p_site) on conflict (id) do update set url = excluded.url, site = coalesce(excluded.site, c.site);
    k := public.nexloot_notify_call('{"a": "keys"}'::jsonb);     -- Schlüsselpaar: der private Teil geht direkt in den Vault
    if coalesce(k->>'pub', '') !~ '^[A-Za-z0-9_-]{87}$' or coalesce(k->>'priv', '') !~ '^[A-Za-z0-9_-]{43}$' then raise exception 'NexLoot: Schlüssel nicht bekommen'; end if;
    execute 'select id from vault.secrets where name = $1' into vid using 'nexloot_vapid';
    if vid is null then execute 'select vault.create_secret($1, $2, $3)' using k->>'priv', 'nexloot_vapid', 'NexLoot: Schlüssel für Mitteilungen';
    else execute 'select vault.update_secret($1, $2)' using vid, k->>'priv'; end if;
    update public.nexloot_notify_cfg set pub = k->>'pub' where id = 1;
  end if;
  execute 'select cron.schedule($1, $2, $3)' using 'nexloot-mitteilungen', '*/2 * * * *', 'select public.nexloot_notify_tick()';
  return 'eingerichtet';
end $function$;
revoke all on function public.nexloot_notify_init(p_project text, p_site text) from public, anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_notify_me(p_guild text, p_endpoint text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare u public.nexloot_users;
begin
  perform public.nexloot_view_need(p_guild);
  u := public.nexloot_touch(p_guild);
  update public.nexloot_notify_dev set seen_at = now() where endpoint = p_endpoint and guild = p_guild and discord_id = u.discord_id;
  return jsonb_build_object('key', (select c.pub from public.nexloot_notify_cfg c where c.id = 1),
    'dev', (select jsonb_build_object('opt', d.opt, 'lang', d.lang, 'ok_at', extract(epoch from d.ok_at)::bigint)
              from public.nexloot_notify_dev d where d.endpoint = p_endpoint and d.guild = p_guild and d.discord_id = u.discord_id),
    'n', (select count(*) from public.nexloot_notify_dev d where d.guild = p_guild and d.discord_id = u.discord_id),
    'ios', exists (select 1 from public.nexloot_notify_dev d where d.guild = p_guild and d.discord_id = u.discord_id and d.device in ('iPhone', 'iPad')));
end $function$;
revoke all on function public.nexloot_notify_me(p_guild text, p_endpoint text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_notify_me(p_guild text, p_endpoint text) to authenticated;
CREATE OR REPLACE FUNCTION public.nexloot_notify_mine(p_places jsonb, p_chars text[], OUT ch text, OUT pl text)
 RETURNS record
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select c.n, p_places->>c.n from unnest(p_chars) with ordinality c(n, i) where p_places ? c.n
   order by (p_places->>c.n = 'b'), c.i limit 1
$function$;
revoke all on function public.nexloot_notify_mine(p_places jsonb, p_chars text[], OUT ch text, OUT pl text) from public, anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_notify_msg(p_site text, p_lang text, p_title text, p_body text, p_url text, p_tag text)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select jsonb_build_object('web_push', 8030, 'notification', jsonb_strip_nulls(jsonb_build_object('title', p_title, 'body', p_body, 'lang', p_lang, 'dir', 'ltr',
           'navigate', p_site || coalesce(p_url, ''), 'tag', p_tag)))
$function$;
revoke all on function public.nexloot_notify_msg(p_site text, p_lang text, p_title text, p_body text, p_url text, p_tag text) from public, anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_notify_off(p_guild text, p_endpoint text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare me record;
begin
  select * into me from public.nexloot_my_discord();
  delete from public.nexloot_notify_dev where endpoint = p_endpoint and guild = p_guild and discord_id = me.did;
  return jsonb_build_object('ok', true);
end $function$;
revoke all on function public.nexloot_notify_off(p_guild text, p_endpoint text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_notify_off(p_guild text, p_endpoint text) to authenticated;
CREATE OR REPLACE FUNCTION public.nexloot_notify_places(d jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select coalesce(jsonb_object_agg(x.n, x.p), '{}'::jsonb) from (
    select distinct on (y.n) y.n, y.p from (
      select e.n, g.i::text as p, g.i as o
        from jsonb_array_elements(case when jsonb_typeof(d->'groups') = 'array' then d->'groups' else '[]'::jsonb end) with ordinality g(v, i),
             jsonb_array_elements_text(case when jsonb_typeof(g.v) = 'array' then g.v else '[]'::jsonb end) e(n)
      union all
      select b.n, 'b', 99 from jsonb_array_elements_text(case when jsonb_typeof(d->'bench') = 'array' then d->'bench' else '[]'::jsonb end) b(n)
    ) y where y.n is not null and y.n <> '' order by y.n, y.o) x
$function$;
revoke all on function public.nexloot_notify_places(d jsonb) from public, anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_notify_queue()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  now_s bigint := (extract(epoch from now()))::bigint;
  s public.nexloot_setups;
  st public.nexloot_notify_setup;
  d record;
  pl jsonb;
  a record;
  x record;
  och text; -- womit und wo jemand beim letzten Mal stand
  opl text;
  neu boolean;
  k text;
  mins integer;
  n integer := 0;
begin
  -- neue und geänderte Setups, sobald zwei Minuten niemand mehr daran geändert hat: nur, wen es betrifft
  for s in select q.* from public.nexloot_setups q
            where q.status = 'published' and q.starts_at > now_s - 600 and q.starts_at < now_s + 60 * 86400 and q.updated_at < now() - interval '2 minutes'
              and not exists (select 1 from public.nexloot_notify_setup t where t.setup_id = q.id and t.rev = q.rev)
            order by q.starts_at, q.id limit 20 loop
    select * into st from public.nexloot_notify_setup t where t.setup_id = s.id;
    neu := st.setup_id is null or st.places is null;
    pl := public.nexloot_notify_places(s.data);
    for d in select v.*, l.chars from public.nexloot_notify_dev v
               join (select k.guild, k.discord_id, array_agg(k.char_name order by k.fav desc, k.char_name) as chars from public.nexloot_links k where k.ok group by k.guild, k.discord_id) l
                 on l.guild = v.guild and l.discord_id = v.discord_id
              where v.guild = s.guild and coalesce(v.opt->>'setup', 'true') <> 'false' loop
      select * into a from public.nexloot_notify_mine(pl, d.chars);
      och := null; opl := null;
      if not neu then select m.ch, m.pl into och, opl from public.nexloot_notify_mine(st.places, d.chars) m; end if;
      k := case when neu then case when a.pl is not null then 'neu' end
                when (a.pl is null) <> (opl is null) or (a.pl = 'b') is distinct from (opl = 'b') then 'anders'
                when a.pl is not null and st.starts_at is distinct from s.starts_at then 'zeit' end;
      if k is null then continue; end if;
      select * into x from public.nexloot_notify_text(k, d.lang, d.tz, s, coalesce(a.ch, och), cardinality(d.chars) > 1, a.pl, opl, st.starts_at, null);
      insert into public.nexloot_notify_out (dev_id, kind, title, body, url, tag, until)
        values (d.id, 'setup', left(x.title, 120), left(x.body, 400), '#setup=' || s.id, 'setup-' || s.id, to_timestamp(s.starts_at));
      n := n + 1;
    end loop;
    insert into public.nexloot_notify_setup as z (setup_id, guild, rev, places, starts_at, remind_for)
      values (s.id, s.guild, s.rev, pl, s.starts_at, case when neu and s.starts_at < now_s + 3900 then s.starts_at end) -- (steht erst kurz vorher: keine zweite Mitteilung)
      on conflict (setup_id) do update set rev = excluded.rev, places = excluded.places, starts_at = excluded.starts_at, remind_for = coalesce(excluded.remind_for, z.remind_for);
  end loop;
  -- eine Stunde vorher
  for s in select q.* from public.nexloot_setups q
            where q.status = 'published' and q.starts_at between now_s + 1200 and now_s + 3660
              and not exists (select 1 from public.nexloot_notify_setup t where t.setup_id = q.id and t.remind_for = q.starts_at) loop
    pl := public.nexloot_notify_places(s.data);
    mins := round((s.starts_at - now_s) / 60.0)::integer;
    for d in select v.*, l.chars from public.nexloot_notify_dev v
               join (select k.guild, k.discord_id, array_agg(k.char_name order by k.fav desc, k.char_name) as chars from public.nexloot_links k where k.ok group by k.guild, k.discord_id) l
                 on l.guild = v.guild and l.discord_id = v.discord_id
              where v.guild = s.guild and coalesce(v.opt->>'remind', 'true') <> 'false' loop
      select * into a from public.nexloot_notify_mine(pl, d.chars);
      if a.pl is null then continue; end if;
      select * into x from public.nexloot_notify_text('bald', d.lang, d.tz, s, a.ch, cardinality(d.chars) > 1, a.pl, null, null, mins);
      insert into public.nexloot_notify_out (dev_id, kind, title, body, url, tag, until)
        values (d.id, 'remind', left(x.title, 120), left(x.body, 400), '#setup=' || s.id, 'bald-' || s.id, to_timestamp(s.starts_at));
      n := n + 1;
    end loop;
    insert into public.nexloot_notify_setup as z (setup_id, guild, remind_for) values (s.id, s.guild, s.starts_at)
      on conflict (setup_id) do update set remind_for = excluded.remind_for;
  end loop;
  return n;
end $function$;
revoke all on function public.nexloot_notify_queue() from public, anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_notify_rot(d jsonb, p_char text, p_place text, p_lang text)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE
AS $function$
declare
  b jsonb := case when jsonb_typeof(d->'rot'->'b') = 'array' then d->'rot'->'b' else '[]'::jsonb end;
  o jsonb := case when jsonb_typeof(d->'rot'->'o') = 'array' then d->'rot'->'o' else '[]'::jsonb end;
  n integer := jsonb_array_length(b);
  l text[] := '{}';
  i integer;
  raus boolean;
  s text;
begin
  if n = 0 then return ''; end if;
  for i in 0 .. n - 1 loop
    raus := case when jsonb_typeof(o->i) = 'array' then (o->i) ? p_char else false end;
    if raus = (p_place <> 'b') then l := l || coalesce(nullif(btrim(split_part(b->i->>'n', ',', 1)), ''), '?'); end if;
  end loop;
  if cardinality(l) = 0 then return ''; end if;
  if p_place <> 'b' and cardinality(l) = n then return ''; end if;
  if cardinality(l) > 3 then
    if p_place = 'b' then return case when p_lang = 'en' then format(' You are in for %s of %s bosses.', cardinality(l), n) else format(' Du bist bei %s von %s Bossen dabei.', cardinality(l), n) end; end if;
    return case when p_lang = 'en' then format(' You sit out %s of %s bosses.', cardinality(l), n) else format(' Du setzt bei %s von %s Bossen aus.', cardinality(l), n) end;
  end if;
  s := case when cardinality(l) = 1 then l[1]
            else array_to_string(l[1:cardinality(l) - 1], ', ') || case when p_lang = 'en' then ' and ' else ' und ' end || l[cardinality(l)] end;
  if p_place = 'b' then return case when p_lang = 'en' then format(' You come in for %s.', s) else format(' Du kommst rein bei %s.', s) end; end if;
  return case when p_lang = 'en' then format(' You sit out %s.', s) else format(' Du setzt aus bei %s.', s) end;
end $function$;
revoke all on function public.nexloot_notify_rot(d jsonb, p_char text, p_place text, p_lang text) from public, anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_notify_set(p_guild text, p_dev jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  u public.nexloot_users;
  e text := p_dev->>'endpoint';
  site text := p_dev->>'site';
  z text := p_dev->>'tz';
  op jsonb;
begin
  perform public.nexloot_view_need(p_guild);
  u := public.nexloot_touch(p_guild);
  if e is null or length(e) > 1000 or e !~ '^https://([a-z0-9-]+\.)*(push\.apple\.com|fcm\.googleapis\.com|push\.services\.mozilla\.com|notify\.windows\.com)/' then
    raise exception 'NexLoot: Dieser Browser wird für Mitteilungen nicht unterstützt';
  end if;
  if coalesce(p_dev->>'p256dh', '') !~ '^[A-Za-z0-9_-]{80,100}$' or coalesce(p_dev->>'auth', '') !~ '^[A-Za-z0-9_-]{16,40}$'
     or coalesce(site, '') !~ '^https://[A-Za-z0-9.-]+(/[A-Za-z0-9._~/-]*)?$' or length(site) > 200 then
    raise exception 'NexLoot: ungültige Angaben vom Browser';
  end if;
  op := jsonb_build_object('setup', coalesce(p_dev->'opt'->'setup' <> 'false'::jsonb, true), 'remind', coalesce(p_dev->'opt'->'remind' <> 'false'::jsonb, true));
  if z is null or not exists (select 1 from pg_catalog.pg_timezone_names t where t.name = z) then z := 'Europe/Berlin'; end if;
  if p_dev->>'old' is not null and p_dev->>'old' <> e then -- (der Browser hat eine neue Adresse bekommen)
    delete from public.nexloot_notify_dev where endpoint = p_dev->>'old' and guild = p_guild and discord_id = u.discord_id;
  end if;
  insert into public.nexloot_notify_dev as d (guild, discord_id, endpoint, p256dh, auth, device, lang, tz, site, opt)
    values (p_guild, u.discord_id, e, p_dev->>'p256dh', p_dev->>'auth', left(p_dev->>'device', 40), case when p_dev->>'lang' = 'en' then 'en' else 'de' end, z, site, op)
    on conflict (endpoint) do update set guild = excluded.guild, discord_id = excluded.discord_id, p256dh = excluded.p256dh, auth = excluded.auth, device = excluded.device,
      lang = excluded.lang, tz = excluded.tz, site = excluded.site, opt = excluded.opt, seen_at = now(), fails = 0;
  delete from public.nexloot_notify_dev where guild = p_guild and discord_id = u.discord_id -- (höchstens zehn Geräte je Konto)
     and id not in (select x.id from public.nexloot_notify_dev x where x.guild = p_guild and x.discord_id = u.discord_id order by x.seen_at desc, x.id desc limit 10);
  return public.nexloot_notify_me(p_guild, e);
end $function$;
revoke all on function public.nexloot_notify_set(p_guild text, p_dev jsonb) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_notify_set(p_guild text, p_dev jsonb) to authenticated;
CREATE OR REPLACE FUNCTION public.nexloot_notify_test(p_guild text, p_endpoint text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  me record;
  d public.nexloot_notify_dev;
  v jsonb;
  st integer;
  en boolean;
begin
  perform public.nexloot_view_need(p_guild);
  select * into me from public.nexloot_my_discord();
  update public.nexloot_notify_dev set test_at = now() where endpoint = p_endpoint and guild = p_guild and discord_id = me.did and (test_at is null or test_at < now() - interval '8 seconds')
    returning * into d;
  if d.id is null then
    if exists (select 1 from public.nexloot_notify_dev where endpoint = p_endpoint and guild = p_guild and discord_id = me.did) then raise exception 'NexLoot: Bitte kurz warten'; end if;
    return jsonb_build_object('ok', false, 'gone', true);
  end if;
  v := public.nexloot_notify_vapid();
  if v is null then raise exception 'NexLoot: Mitteilungen sind noch nicht eingerichtet'; end if;
  en := d.lang = 'en';
  st := coalesce((public.nexloot_notify_call(jsonb_build_object('a', 'push', 'vapid', v, 'm', jsonb_build_array(jsonb_build_object('id', 0, 'e', d.endpoint, 'p', d.p256dh, 'k', d.auth, 'ttl', 300,
          'd', public.nexloot_notify_msg(d.site, d.lang, case when en then 'It works!' else 'Es klappt!' end,
             case when en then 'This is what a notification from Nex looks like.' else 'So sieht eine Mitteilung von Nex aus.' end, '', 'test')))), 12000)->'r'->0->>'s')::integer, 0);
  if st between 200 and 299 then update public.nexloot_notify_dev set ok_at = now(), fails = 0 where id = d.id;
  elsif st in (404, 410) then delete from public.nexloot_notify_dev where id = d.id; end if;
  return jsonb_build_object('ok', st between 200 and 299, 'gone', st in (404, 410), 'status', st);
end $function$;
revoke all on function public.nexloot_notify_test(p_guild text, p_endpoint text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_notify_test(p_guild text, p_endpoint text) to authenticated;
CREATE OR REPLACE FUNCTION public.nexloot_notify_text(p_kind text, p_lang text, p_tz text, s nexloot_setups, p_char text, p_many boolean, p_place text, p_old text, p_old_start bigint, p_min integer, OUT title text, OUT body text)
 RETURNS record
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  en boolean := p_lang = 'en';
  w text := public.nexloot_notify_when(s.starts_at, p_tz, p_lang);
  t text := left(s.title, 60);
  f text := split_part(coalesce(p_char, ''), ' ', 1);
  mit text := case when not p_many or f = '' then '' when en then ' with ' || f else ' mit ' || f end;
  da text;
  rot text := case when p_place is null then '' else public.nexloot_notify_rot(s.data, p_char, p_place, p_lang) end;
begin
  da := case when p_place is null then case when en then 'you are no longer in the setup' else 'du stehst nicht mehr im Setup' end
             when p_place = 'b' then case when en then 'you are on the bench' || mit else 'du stehst' || mit || ' auf der Ersatzbank' end
             else case when en then 'you are in' || mit || ' (group ' || p_place || ')' else 'du bist' || mit || ' dabei (Gruppe ' || p_place || ')' end end;
  if p_kind = 'bald' then
    title := case when p_min between 50 and 65 then case when en then 'Raid in 1 hour' else 'Raid in 1 Stunde' end
                  else case when en then format('Raid in %s minutes', p_min) else format('Raid in %s Minuten', p_min) end end;
    body := t || ', ' || public.nexloot_notify_when(s.starts_at, p_tz, p_lang, false) || '. ' || upper(left(da, 1)) || substr(da, 2) || '.' || rot
            || case when p_place = 'b' then '' when en then ' Remember your consumables!' else ' Denk an deine Consumables!' end;
  elsif p_kind = 'neu' then
    title := case when en then 'Setup is ready: ' else 'Setup steht: ' end || t;
    body := w || ' – ' || da || '.' || rot;
  elsif p_kind = 'zeit' then
    title := case when en then 'New time: ' else 'Neue Uhrzeit: ' end || t;
    body := case when en then 'Now ' || w || ' (was ' else 'Jetzt ' || w || ' (vorher ' end || public.nexloot_notify_when(p_old_start, p_tz, p_lang) || ').';
  else
    title := case when p_old is null and p_place = 'b' then case when en then 'Bench: ' else 'Ersatzbank: ' end
                  when p_old is null then case when en then 'You are in: ' else 'Du bist dabei: ' end
                  else case when en then 'Change: ' else 'Änderung: ' end end || t;
    if p_old is not null and p_place is not null then -- ("du bist jetzt dabei")
      da := case when p_place = 'b' then case when en then 'you are now on the bench' || mit else 'du stehst jetzt' || mit || ' auf der Ersatzbank' end
                 else case when en then 'you are now in' || mit || ' (group ' || p_place || ')' else 'du bist jetzt' || mit || ' dabei (Gruppe ' || p_place || ')' end end;
    end if;
    body := w || ' – ' || da || '.' || rot;
  end if;
end $function$;
revoke all on function public.nexloot_notify_text(p_kind text, p_lang text, p_tz text, s nexloot_setups, p_char text, p_many boolean, p_place text, p_old text, p_old_start bigint, p_min integer, OUT title text, OUT body text) from public, anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_notify_tick()
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare a integer := 0; b integer := 0;
begin
  if not pg_try_advisory_xact_lock(hashtext('nexloot_notify_tick')) then return 'läuft schon'; end if;
  if not exists (select 1 from public.nexloot_notify_cfg) then return 'nicht eingerichtet'; end if;
  begin a := public.nexloot_notify_queue(); exception when others then raise warning 'NexLoot Mitteilungen: %', sqlerrm; end;
  b := public.nexloot_notify_flush();
  begin -- (das Protokoll dieses Zeitplans nicht voll laufen lassen)
    if extract(minute from now()) < 2 then
      execute 'delete from cron.job_run_details where end_time < now() - interval ''2 days'' and jobid in (select jobid from cron.job where jobname = ''nexloot-mitteilungen'')';
    end if;
  exception when others then null;
  end;
  return a || ' neu, ' || b || ' verschickt';
end $function$;
revoke all on function public.nexloot_notify_tick() from public, anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_notify_vapid()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare v text;
begin
  execute 'select decrypted_secret from vault.decrypted_secrets where name = $1 limit 1' into v using 'nexloot_vapid';
  return (select jsonb_build_object('pub', c.pub, 'priv', v, 'sub', coalesce(c.site, 'https://supabase.com')) from public.nexloot_notify_cfg c where c.id = 1 and v is not null);
end $function$;
revoke all on function public.nexloot_notify_vapid() from public, anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_notify_when(p_t bigint, p_tz text, p_lang text, p_day boolean DEFAULT true)
 RETURNS text
 LANGUAGE sql
 STABLE
AS $function$
  select case when p_lang = 'en' then case when p_day then to_char(x.t, 'Dy DD Mon, ') else '' end || to_char(x.t, 'HH24:MI')
              else case when p_day then (array['So', 'Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa'])[extract(dow from x.t)::integer + 1] || ' ' || to_char(x.t, 'DD.MM., ') else '' end
                   || to_char(x.t, 'HH24:MI') || ' Uhr' end
    from (select to_timestamp(p_t) at time zone p_tz as t) x
$function$;
revoke all on function public.nexloot_notify_when(p_t bigint, p_tz text, p_lang text, p_day boolean) from public, anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_prio_clean(p jsonb, n integer DEFAULT 20)
 RETURNS integer[]
 LANGUAGE plpgsql
 IMMUTABLE
AS $function$
declare
  out int[] := '{}';
  e jsonb;
  v bigint;
begin
  if p is null or jsonb_typeof(p) <> 'array' then return out; end if;
  for e in select value from jsonb_array_elements(p) loop
    if jsonb_typeof(e) <> 'number' then continue; end if;
    v := floor((e #>> '{}')::numeric)::bigint;
    if v <= 0 or v > 2147483647 or v::int = any(out) then continue; end if;
    out := out || v::int;
    if coalesce(array_length(out, 1), 0) >= n then exit; end if;
  end loop;
  return out;
end $function$;
revoke all on function public.nexloot_prio_clean(p jsonb, n integer) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_prio_clean(p jsonb, n integer) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_prio_list(p_guild text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin -- nexloot-schutz:mitglieder (nexloot_zugang.sql): Webapp nur für Mitglieder
  perform public.nexloot_view_need($1);
  return public.nexloot_prio_list__offen($1);
end $function$;
revoke all on function public.nexloot_prio_list(p_guild text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_prio_list(p_guild text) to anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_prio_list__offen(p_guild text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_object_agg(char_name, jsonb_build_object('at', at, 'by', by_name, 'l', to_jsonb(l), 'h', to_jsonb(h), 'n', n)
                  order by char_name), '{}'::jsonb)
    from public.nexloot_prio where guild = p_guild
$function$;
revoke all on function public.nexloot_prio_list__offen(p_guild text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_prio_list__offen(p_guild text) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_prio_list_app(p_guild text, p_secret text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  perform public.nexloot_app_enter(p_guild, p_secret);
  return public.nexloot_prio_list(p_guild);
end $function$;
revoke all on function public.nexloot_prio_list_app(p_guild text, p_secret text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_prio_list_app(p_guild text, p_secret text) to anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_prio_note(t text)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE
AS $function$
declare
  s text;
begin
  if t is null then return null; end if;
  s := regexp_replace(t, '[,;:|\t\n\r]', ' ', 'g');
  s := regexp_replace(s, '[ \t\n\r\f\v]+', ' ', 'g');
  s := btrim(s, E' \t\r\n');
  if octet_length(s) > 30 then
    -- nach 30 Bytes abschneiden; ein angeschnittenes Sonderzeichen fällt weg, eines genau am Ende auch (wie im Addon)
    while octet_length(s) > 30 loop s := left(s, -1); end loop;
    if octet_length(s) = 30 and ascii(right(s, 1)) > 127 then s := left(s, -1); end if;
  end if;
  if s = '' then return null; end if;
  return s;
end $function$;
revoke all on function public.nexloot_prio_note(t text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_prio_note(t text) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_prio_notes(p jsonb, l integer[])
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
AS $function$
declare
  out jsonb := '{}'::jsonb;
  k text;
  v jsonb;
  id bigint;
  s text;
begin
  if p is null or jsonb_typeof(p) <> 'object' or l is null then return out; end if;
  for k, v in select key, value from jsonb_each(p) loop
    if k !~ '^[0-9]{1,10}$' or jsonb_typeof(v) <> 'string' then continue; end if;
    id := k::bigint;
    if id <= 0 or id > 2147483647 or not (id::int = any(l)) then continue; end if;
    s := public.nexloot_prio_note(v #>> '{}');
    if s is not null then out := out || jsonb_build_object(id::text, s); end if;
  end loop;
  return out;
end $function$;
revoke all on function public.nexloot_prio_notes(p jsonb, l integer[]) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_prio_notes(p jsonb, l integer[]) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_prio_push(p_guild text, p_lists jsonb, p_secret text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  r record;
  a bigint;
  cnt int := 0;
  l int[];
  h int[];
  nn jsonb;
begin
  perform public.nexloot_check(p_guild, p_secret);
  if p_lists is null or jsonb_typeof(p_lists) <> 'object' then raise exception 'NexLoot: ungültige Daten'; end if;
  for r in select key, value from jsonb_each(p_lists) loop
    if r.key is null or length(r.key) < 2 or length(r.key) > 64 or jsonb_typeof(r.value) <> 'object' then continue; end if;
    a := floor(coalesce((r.value->>'at')::numeric, 0))::bigint;
    if a <= 0 then continue; end if;
    l := public.nexloot_prio_clean(r.value->'l', 20);
    h := array(select x from unnest(public.nexloot_prio_clean(r.value->'h', 20)) x where x = any(l));
    nn := case when r.value ? 'n' then public.nexloot_prio_notes(r.value->'n', l) else null end;
    insert into public.nexloot_prio as p (guild, char_name, at, by_name, l, h, n, updated_at)
      values (p_guild, r.key, a, left(coalesce(r.value->>'by', r.key), 64), l, h, coalesce(nn, '{}'::jsonb), now())
      on conflict (guild, char_name) do update
        set at = excluded.at, by_name = excluded.by_name, l = excluded.l, h = excluded.h,
            n = case when nn is null then public.nexloot_prio_notes(p.n, excluded.l) else excluded.n end, updated_at = now()
        where p.at < excluded.at;
    if found then cnt := cnt + 1; end if;
  end loop;
  return jsonb_build_object('ok', true, 'n', cnt);
end $function$;
revoke all on function public.nexloot_prio_push(p_guild text, p_lists jsonb, p_secret text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_prio_push(p_guild text, p_lists jsonb, p_secret text) to anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_prio_set(p_guild text, p_char text, p_l jsonb, p_h jsonb, p_n jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  u public.nexloot_users;
  own boolean;
  old bigint;
  oldn jsonb;
  a bigint;
  l int[];
  h int[];
  nn jsonb;
begin
  -- nexloot-0.52: eigene Charaktere nur mit bestätigter Verknüpfung (Offizier oder /nex code)
  u := public.nexloot_touch(p_guild);
  own := exists (select 1 from public.nexloot_links k where k.guild = p_guild and k.char_name = p_char and k.discord_id = u.discord_id
                  and coalesce((to_jsonb(k) ->> 'ok')::boolean, true));
  if not own and u.role <> 'officer' then
    if exists (select 1 from public.nexloot_links k where k.guild = p_guild and k.char_name = p_char and k.discord_id = u.discord_id) then
      raise exception 'NexLoot: Die Verknüpfung mit % wartet noch auf Freigabe (durch einen Offizier oder mit /nex code im Spiel)', p_char using errcode = '42501';
    end if;
    raise exception 'NexLoot: nur für deine eigenen Charaktere (erst unter „Mein Charakter“ verknüpfen)' using errcode = '42501';
  end if;
  if not own and not public.nexloot_known_char(p_guild, p_char) then raise exception 'NexLoot: unbekannter Charakter'; end if;
  if jsonb_typeof(p_l) = 'array' and jsonb_array_length(p_l) > 20 then raise exception 'NexLoot: höchstens 20 Items'; end if;
  if jsonb_typeof(p_n) = 'object' and (select count(*) from jsonb_object_keys(p_n)) > 50 then raise exception 'NexLoot: ungültige Daten'; end if;
  l := public.nexloot_prio_clean(p_l, 20);
  h := array(select x from unnest(public.nexloot_prio_clean(p_h, 20)) x where x = any(l));
  select at, n into old, oldn from public.nexloot_prio where guild = p_guild and char_name = p_char for update;
  nn := public.nexloot_prio_notes(case when jsonb_typeof(p_n) = 'object' then p_n else oldn end, l);
  a := greatest(extract(epoch from now())::bigint, coalesce(old, 0) + 1);
  insert into public.nexloot_prio as p (guild, char_name, at, by_name, l, h, n, updated_at)
    values (p_guild, p_char, a, left(case when own then p_char else coalesce(u.name, 'Offizier') end, 64), l, h, nn, now())
    on conflict (guild, char_name) do update
      set at = excluded.at, by_name = excluded.by_name, l = excluded.l, h = excluded.h, n = excluded.n, updated_at = now();
  return jsonb_build_object('char', p_char, 'at', a, 'by', case when own then p_char else u.name end, 'l', to_jsonb(l), 'h', to_jsonb(h), 'n', nn);
end $function$;
revoke all on function public.nexloot_prio_set(p_guild text, p_char text, p_l jsonb, p_h jsonb, p_n jsonb) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_prio_set(p_guild text, p_char text, p_l jsonb, p_h jsonb, p_n jsonb) to authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_public_guild(p_guild text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((select (value #>> '{}')::boolean from public.nexloot_settings
                    where guild = p_guild and key = 'public_guild' and jsonb_typeof(value) = 'boolean'), true)
$function$;
revoke all on function public.nexloot_public_guild(p_guild text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_public_guild(p_guild text) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_push(p_guild text, p_rev bigint, p_data jsonb, p_by text, p_secret text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare cur bigint;
begin
  perform public.nexloot_check(p_guild, p_secret);
  if p_rev is null or p_rev < 1 or p_data is null or jsonb_typeof(p_data) <> 'object' then
    raise exception 'NexLoot: ungültige Daten';
  end if;
  select rev into cur from public.nexloot_state where guild = p_guild for update;
  if cur is not null and p_rev <= cur then
    return jsonb_build_object('ok', false, 'rev', cur);
  end if;
  insert into public.nexloot_state as s (guild, rev, data, updated_at, updated_by)
    values (p_guild, p_rev, p_data, now(), p_by)
    on conflict (guild) do update set rev = excluded.rev, data = excluded.data,
      updated_at = excluded.updated_at, updated_by = excluded.updated_by
    where s.rev < excluded.rev;
  insert into public.nexloot_snapshots (guild, rev, data, created_by) values (p_guild, p_rev, p_data, p_by);
  delete from public.nexloot_snapshots
    where guild = p_guild and id < (select min(id) from (select id from public.nexloot_snapshots
      where guild = p_guild order by id desc limit 300) k);
  return jsonb_build_object('ok', true, 'rev', p_rev);
end $function$;
revoke all on function public.nexloot_push(p_guild text, p_rev bigint, p_data jsonb, p_by text, p_secret text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_push(p_guild text, p_rev bigint, p_data jsonb, p_by text, p_secret text) to anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_raid_bosses(p_guild text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare r jsonb;
begin
  perform public.nexloot_need_officer(p_guild);
  with p as (
    select f.inst, f.e, max(f.boss) as boss, f.t, count(distinct f.name) as np from public.nexloot_cons_fights f
     where f.guild = p_guild and f.inst is not null and f.e > 0 and f.t > extract(epoch from now())::bigint - 180 * 86400
     group by f.inst, f.e, f.t),
  ri as (select inst from p group by inst having max(np) >= 6),
  d as (select p.*, to_char(to_timestamp(p.t - 6 * 3600) at time zone public.nexloot_tz(p_guild), 'YYYY-MM-DD') as tag from p where p.inst in (select inst from ri)),
  fb as (select inst, e, max(boss) as boss, tag, min(t) as t from d group by inst, e, tag),
  f0 as (select inst, tag, min(t) as t0 from d group by inst, tag),
  be as (select fb.inst, fb.e, max(fb.boss) as boss, avg(fb.t - f0.t0) as o from fb join f0 on f0.inst = fb.inst and f0.tag = fb.tag group by fb.inst, fb.e)
  select coalesce(jsonb_agg(q.x order by q.i), '[]'::jsonb) into r from (
    select inst as i, jsonb_build_object('i', inst, 'b', jsonb_agg(jsonb_build_object('e', e, 'n', coalesce(boss, 'Boss ' || e)) order by o, e)) as x
      from be group by inst) q;
  return r;
end $function$;
revoke all on function public.nexloot_raid_bosses(p_guild text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_raid_bosses(p_guild text) to authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_raid_buffs(p_guild text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin -- nexloot-schutz:mitglieder (nexloot_zugang.sql): Webapp nur für Mitglieder
  perform public.nexloot_view_need($1);
  return public.nexloot_raid_buffs__offen($1);
end $function$;
revoke all on function public.nexloot_raid_buffs(p_guild text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_raid_buffs(p_guild text) to anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_raid_buffs__offen(p_guild text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select (select s.value from public.nexloot_settings s where s.guild = p_guild and s.key = 'raid_buffs')
$function$;
revoke all on function public.nexloot_raid_buffs__offen(p_guild text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_raid_buffs__offen(p_guild text) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_raid_buffs_set(p_guild text, p_ids jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  me public.nexloot_users;
  v jsonb;
begin
  me := public.nexloot_need_officer(p_guild);
  if p_ids is null or jsonb_typeof(p_ids) <> 'array' or jsonb_array_length(p_ids) > 80
     or exists (select 1 from jsonb_array_elements(p_ids) e where jsonb_typeof(e) <> 'string' or (e #>> '{}') !~ '^[a-z0-9]{1,16}$') then
    raise exception 'NexLoot: ungültige Buff-Liste';
  end if;
  select jsonb_build_object('ids', coalesce(jsonb_agg(x.id order by x.pos), '[]'::jsonb)) into v
    from (select t.id, min(t.pos) as pos from jsonb_array_elements_text(p_ids) with ordinality as t(id, pos) group by t.id) x;
  insert into public.nexloot_settings (guild, key, value, updated_by, updated_at)
    values (p_guild, 'raid_buffs', v, me.name, now())
    on conflict (guild, key) do update set value = excluded.value, updated_by = excluded.updated_by, updated_at = now();
  return v;
end $function$;
revoke all on function public.nexloot_raid_buffs_set(p_guild text, p_ids jsonb) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_raid_buffs_set(p_guild text, p_ids jsonb) to authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_recipes(p_guild text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin -- nexloot-schutz:gilde (nexloot_zugang.sql): Webapp nur für Mitglieder
  perform public.nexloot_view_need_pub($1);
  return public.nexloot_recipes__offen($1);
end $function$;
revoke all on function public.nexloot_recipes(p_guild text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_recipes(p_guild text) to anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_recipes__offen(p_guild text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
  with r as (
    select r.name, r.prof, r.skill, r.at, r.ids
      from public.nexloot_recipes r
     where r.guild = p_guild and r.ids <> ''
       and not exists (select 1 from public.nexloot_members m where m.guild = r.guild and m.name = r.name and not m.in_guild)
  ), x as (   -- jede Kennung einzeln (ord: Reihenfolge in der Liste)
    select r.name, r.prof, r.at, u.id, u.ord
      from r, unnest(string_to_array(r.ids, ',')) with ordinality as u(id, ord)
  ), dup as ( -- 0.54.7: dieselbe Kennung bei einem Spieler in mehreren Berufen
    select x.name, x.id from x group by x.name, x.id having count(distinct x.prof) > 1
  ), cnt as (
    select x.id, x.prof, count(distinct x.name) as c from x join (select distinct id from dup) d using (id) group by x.id, x.prof
  ), lose as ( -- bleibt nur im Beruf, in dem die meisten anderen sie haben; Gleichstand: ältere Liste
    select q.name, q.prof, q.id from (
      select x.name, x.prof, x.id,
             row_number() over (partition by x.name, x.id order by c.c desc, x.at asc, x.prof) as rk
        from x join dup d using (name, id) join cnt c using (id, prof)
    ) q where q.rk > 1
  ), cl as (
    select r.name, r.prof, r.skill, r.at,
           case when exists (select 1 from lose l where l.name = r.name and l.prof = r.prof)
                then coalesce((select string_agg(x.id, ',' order by x.ord) from x
                                where x.name = r.name and x.prof = r.prof
                                  and not exists (select 1 from lose l where l.name = x.name and l.prof = x.prof and l.id = x.id)), '')
                else r.ids end as ids
      from r
  )
  select jsonb_build_object(
    'r', coalesce((
      select jsonb_agg(jsonb_build_object('n', cl.name, 'p', cl.prof, 's', cl.skill, 'at', cl.at, 'l', cl.ids) order by cl.name, cl.prof)
        from cl where cl.ids <> ''
    ), '[]'::jsonb),
    'names', coalesce((
      select jsonb_object_agg(g.lang, g.m) from (
        select n.lang, jsonb_object_agg(n.id, n.name) as m
          from public.nexloot_recipe_names n where n.guild = p_guild group by n.lang
      ) g
    ), '{}'::jsonb)
  );
$function$;
revoke all on function public.nexloot_recipes__offen(p_guild text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_recipes__offen(p_guild text) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_recipes_put(p_guild text, p_items jsonb, p_names jsonb, p_lang text, p_by text, p_secret text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  x    jsonb;
  nm   text;
  pr   text;
  sk   int;
  t    bigint;
  l    text;
  hh   text;
  lg   text;
  n    int := 0;
  k    int := 0;
  c    int;
  upby text := left(coalesce(p_by, ''), 64);
begin
  perform public.nexloot_check(p_guild, p_secret);
  if p_items is not null and jsonb_typeof(p_items) = 'array' then
    if jsonb_array_length(p_items) > 3000 then raise exception 'NexLoot: zu viele Rezeptlisten auf einmal'; end if;
    for x in select value from jsonb_array_elements(p_items) loop
      if jsonb_typeof(x) <> 'object' then continue; end if;
      nm := btrim(coalesce(x->>'n', ''));
      pr := coalesce(x->>'p', '');
      t  := case when (x->>'at') ~ '^\d{1,12}$' then (x->>'at')::bigint end;
      if nm = '' or length(nm) > 64 or pr !~ '^[A-Z]{2,3}$' or t is null or t < 1 then continue; end if;
      if coalesce(x->>'del', '') in ('true', '1') then
        l := ''; hh := ''; sk := null;
      else
        l  := coalesce(x->>'l', '');
        if l = '' or length(l) > 60000 or l !~ '^[is][0-9]{1,9}(,[is][0-9]{1,9})*$' then continue; end if;
        hh := left(coalesce(x->>'h', ''), 16);
        sk := case when (x->>'s') ~ '^\d{1,4}$' then least((x->>'s')::int, 1000) end;
      end if;
      insert into public.nexloot_recipes as r (guild, name, prof, skill, at, h, ids, up_by, up_at)
        values (p_guild, nm, pr, sk, t, hh, l, upby, (extract(epoch from now()))::bigint)
      on conflict (guild, name, prof) do update
        set skill = excluded.skill, at = excluded.at, h = excluded.h, ids = excluded.ids,
            up_by = excluded.up_by, up_at = excluded.up_at
        where excluded.at >= r.at and (excluded.ids <> r.ids or excluded.skill is distinct from r.skill or excluded.at > r.at);
      get diagnostics c = row_count;
      n := n + c;
    end loop;
  end if;
  lg := coalesce(nullif(btrim(coalesce(p_lang, '')), ''), 'enUS');
  if lg !~ '^[a-z]{2}[A-Z]{2}$' then lg := 'enUS'; end if;
  if p_names is not null and jsonb_typeof(p_names) = 'object' then
    with v as (
      select e.key as id, left(btrim(e.value #>> '{}'), 120) as nm
        from jsonb_each(p_names) e
       where e.key ~ '^[is][0-9]{1,9}$' and jsonb_typeof(e.value) = 'string' and btrim(e.value #>> '{}') <> ''
       limit 20000
    ), u as (
      insert into public.nexloot_recipe_names as r (guild, id, lang, name)
        select p_guild, v.id, lg, v.nm from v
      on conflict (guild, id, lang) do update set name = excluded.name where r.name <> excluded.name
      returning 1
    )
    select count(*) into k from u;
  end if;
  return jsonb_build_object('ok', true, 'items', n, 'names', k);
end $function$;
revoke all on function public.nexloot_recipes_put(p_guild text, p_items jsonb, p_names jsonb, p_lang text, p_by text, p_secret text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_recipes_put(p_guild text, p_items jsonb, p_names jsonb, p_lang text, p_by text, p_secret text) to anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_restore(p_guild text, p_snapshot bigint, p_secret text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare d jsonb; cur bigint;
begin
  perform public.nexloot_check(p_guild, p_secret);
  select data into d from public.nexloot_snapshots where guild = p_guild and id = p_snapshot;
  if d is null then raise exception 'NexLoot: Sicherung % nicht gefunden', p_snapshot; end if;
  select rev into cur from public.nexloot_state where guild = p_guild for update;
  cur := coalesce(cur, 0) + 1;
  return public.nexloot_push(p_guild, cur, d || jsonb_build_object('restoredFrom', p_snapshot), 'Wiederhergestellt', p_secret);
end $function$;
revoke all on function public.nexloot_restore(p_guild text, p_snapshot bigint, p_secret text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_restore(p_guild text, p_snapshot bigint, p_secret text) to anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_rh_arr(v jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select case when jsonb_typeof(v) = 'array' then v else '[]'::jsonb end
$function$;
revoke all on function public.nexloot_rh_arr(v jsonb) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_rh_arr(v jsonb) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_rh_build(p_guild text, s nexloot_setups, ev jsonb, cr jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  ccl jsonb := public.nexloot_rh_arr(cr->'classes');
  conf jsonb := '{}'::jsonb;
  slots jsonb := '[]'::jsonb;
  seen text[] := '{}';
  g jsonb;
  gi int := 0;
  si int;
  ng int := greatest(1, least(8, round(s.size / 5.0)::int));
  nm text;
  did text;
  ccls text;
  crole text;
  ctal text;
  tspec text;
  drole text;
  guess boolean;
  su jsonb;
  cname text;
  sname text;
  grp jsonb;
  ccats jsonb;
  gnames jsonb;
  dvs jsonb;
  dpos int;
  dk int;
  pl jsonb;
  nouser text[] := '{}';
  nosign text[] := '{}';
  noclass text[] := '{}';
  guessed text[] := '{}';
begin
  -- bisherige Komposition: Bestätigungen merken
  select coalesce(jsonb_object_agg(coalesce(x.v->>'userId', 'n:' || lower(x.v->>'name')), x.v->>'isConfirmed'), '{}'::jsonb) into conf
    from jsonb_array_elements(public.nexloot_rh_arr(cr->'slots')) as x(v)
   where coalesce(x.v->>'isConfirmed', '') <> '' and coalesce(x.v->>'userId', x.v->>'name', '') <> '';
  for g in select x.v from jsonb_array_elements(public.nexloot_rh_arr(s.data->'groups')) as x(v) loop
    gi := gi + 1;
    exit when gi > ng;
    si := 0;
    for nm in select y.v from jsonb_array_elements_text(public.nexloot_rh_arr(g)) as y(v) loop
      si := si + 1;
      exit when si > 5;
      did := (select l.discord_id from public.nexloot_links l where l.guild = p_guild and l.char_name = nm);
      ccls := public.nexloot_rh_char_class(p_guild, nm);
      crole := null; ctal := null; guess := false;
      select m.role, m.talents into crole, ctal from public.nexloot_members m where m.guild = p_guild and m.name = nm;
      if coalesce(crole, '') = '' and ccls in ('ROGUE', 'MAGE', 'WARLOCK', 'HUNTER') then crole := 'D'; end if;
      su := null;
      if did is not null then
        select x.v into su from jsonb_array_elements(public.nexloot_rh_arr(ev->'signUps')) as x(v)
         where x.v->>'userId' = did and public.nexloot_rh_kind(x.v->>'className') = 'ok'
         order by (public.nexloot_rh_wow_class(x.v->>'className', x.v->>'specName') is not distinct from ccls) desc limit 1;
      end if;
      cname := null; sname := null;
      if su is not null and (ccls is null or public.nexloot_rh_wow_class(su->>'className', su->>'specName') is not distinct from ccls
                             or public.nexloot_rh_wow_class(su->>'className', su->>'specName') is null) then
        -- angemeldet: genau so, wie bei Raid-Helper
        cname := su->>'className';
        sname := nullif(su->>'specName', '');
      elsif ccls is not null then
        -- sonst: die Spec des Talentbaums mit den meisten Punkten, wenn sie zur Rolle passt (Talente schickt das Addon ab 0.29)
        tspec := public.nexloot_rh_tree_spec(ccls, public.nexloot_rh_top_tree(ctal));
        if tspec is not null then
          select c.v->>'name', sp.v->>'name' into cname, sname
            from jsonb_array_elements(public.nexloot_rh_arr(ev->'classes')) with ordinality as c(v, ci),
                 jsonb_array_elements(public.nexloot_rh_arr(c.v->'specs')) with ordinality as sp(v, si)
           where ((public.nexloot_rh_class_key(c.v->>'name') is null and lower(sp.v->>'name') = lower(tspec))
                  or (public.nexloot_rh_class_key(c.v->>'name') = ccls and public.nexloot_rh_norm(sp.v->>'name') = public.nexloot_rh_norm(tspec)))
             and (coalesce(crole, '') = '' or public.nexloot_rh_spec_role(sp.v) = crole)
           order by c.ci, sp.si limit 1;
        end if;
        -- sonst: erste Spezialisierung der Klasse mit der Rolle (Vorlagen nach Klassen oder nach Rollen)
        if cname is null and coalesce(crole, '') <> '' then
          select c.v->>'name', sp.v->>'name' into cname, sname
            from jsonb_array_elements(public.nexloot_rh_arr(ev->'classes')) with ordinality as c(v, ci),
                 jsonb_array_elements(public.nexloot_rh_arr(c.v->'specs')) with ordinality as sp(v, si)
           where public.nexloot_rh_wow_class(c.v->>'name', sp.v->>'name') = ccls and public.nexloot_rh_spec_role(sp.v) = crole
           order by c.ci, sp.si limit 1;
        end if;
        -- Rolle unbekannt: die übliche Raid-Rolle der Klasse (Krieger Schaden; Paladin, Priester, Schamane, Druide Heiler)
        if cname is null and coalesce(crole, '') = '' then
          drole := case ccls when 'PALADIN' then 'H' when 'PRIEST' then 'H' when 'SHAMAN' then 'H' when 'DRUID' then 'H' else 'D' end;
          select c.v->>'name', sp.v->>'name' into cname, sname
            from jsonb_array_elements(public.nexloot_rh_arr(ev->'classes')) with ordinality as c(v, ci),
                 jsonb_array_elements(public.nexloot_rh_arr(c.v->'specs')) with ordinality as sp(v, si)
           where public.nexloot_rh_wow_class(c.v->>'name', sp.v->>'name') = ccls and public.nexloot_rh_spec_role(sp.v) = drole
           order by c.ci, sp.si limit 1;
          guess := cname is not null;
        end if;
        -- Vorlage mit Klassen ohne passende Spezialisierung: nur die Klasse
        if cname is null then
          select c.v->>'name' into cname from jsonb_array_elements(public.nexloot_rh_arr(ev->'classes')) as c(v)
           where public.nexloot_rh_class_key(c.v->>'name') = ccls limit 1;
        end if;
        -- zur Not: irgendeine Spezialisierung der Klasse
        if cname is null then
          select c.v->>'name', sp.v->>'name' into cname, sname
            from jsonb_array_elements(public.nexloot_rh_arr(ev->'classes')) with ordinality as c(v, ci),
                 jsonb_array_elements(public.nexloot_rh_arr(c.v->'specs')) with ordinality as sp(v, si)
           where public.nexloot_rh_wow_class(c.v->>'name', sp.v->>'name') = ccls
           order by c.ci, sp.si limit 1;
          guess := cname is not null;
        end if;
      end if;
      -- nur Klassen und Specs, die die Komposition kennt
      if cname is not null and jsonb_array_length(ccl) > 0 then
        if not exists (select 1 from jsonb_array_elements(ccl) as c(v) where c.v->>'name' = cname) then
          cname := null; sname := null;
        elsif sname is not null and not exists (select 1 from jsonb_array_elements(ccl) as c(v), jsonb_array_elements(public.nexloot_rh_arr(c.v->'specs')) as sp(v)
                                                 where c.v->>'name' = cname and sp.v->>'name' = sname) then
          sname := null;
        end if;
      end if;
      if did is null then nouser := nouser || nm; elsif su is null then nosign := nosign || nm; end if;
      if cname is null then
        -- ohne Klasse kann Raid-Helper mit dem Platz nichts anfangen: nicht senden (die Webapp nennt die Namen)
        noclass := noclass || nm;
        continue;
      end if;
      if guess then guessed := guessed || nm; end if;
      -- ein Discord-Konto steht bei Raid-Helper auf höchstens einem Platz (die ID des Platzes ist die des Spielers)
      if did is not null and did = any(seen) then did := null; end if;
      if did is not null then seen := seen || did; end if;
      slots := slots || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('groupNumber', gi, 'slotNumber', si, 'name', nm,
                 'id', did, 'userId', did, 'className', cname, 'specName', sname,
                 'isConfirmed', coalesce(conf->>coalesce(did, 'n:' || lower(nm)), 'unconfirmed'))));
    end loop;
  end loop;
  -- Gruppen (Namen aus Raid-Helper behalten: die k-te Gruppe der bisherigen Komposition, nach Position) und 0.41: Trenner aus
  -- den Kategorien der Webapp (data.cats: ab welcher Gruppe, Name). Gruppen und Trenner teilen sich die Positionen:
  -- Trenner "Gruppe 1" (1), Gruppe 1 (2), Gruppe 2 (3), Trenner "Gruppe 2" (4), Gruppe 3 (5) ...
  -- Anzeige-Einstellungen der Komposition bleiben, wie sie bei Raid-Helper sind.
  select coalesce(jsonb_object_agg(k.cg::text, k.cn), '{}'::jsonb) into ccats
    from (select distinct on (c.cg) c.cg, c.cn
            from (select floor((x.v->>'g')::numeric)::int as cg, x.ix,
                         left(btrim(case when jsonb_typeof(x.v->'n') = 'string' then x.v->>'n' else '' end), 40) as cn
                    from jsonb_array_elements(public.nexloot_rh_arr(s.data->'cats')) with ordinality as x(v, ix)
                   where jsonb_typeof(x.v) = 'object' and jsonb_typeof(x.v->'g') = 'number') c
           where c.cg >= 0 and c.cg < ng
           order by c.cg, c.ix) k;
  select coalesce(jsonb_agg(y.v->>'name' order by y.gp, y.ix), '[]'::jsonb) into gnames
    from (select t.v, t.ix, coalesce(nullif(substring(t.v->>'position' from '^\d+'), '')::int, 0) as gp
            from jsonb_array_elements(public.nexloot_rh_arr(cr->'groups')) with ordinality as t(v, ix)) y;
  grp := '[]'::jsonb; dvs := '[]'::jsonb; dpos := 0; dk := 0;
  for gix in 1 .. ng loop
    if ccats ? (gix - 1)::text then
      dk := dk + 1; dpos := dpos + 1;
      dvs := dvs || jsonb_build_array(jsonb_build_object('name', coalesce(nullif(ccats->>((gix - 1)::text), ''), 'Kategorie ' || dk), 'position', dpos));
    end if;
    dpos := dpos + 1;
    grp := grp || jsonb_build_array(jsonb_build_object('name', coalesce(nullif(gnames->>(gix - 1), ''), 'Group ' || gix), 'position', dpos));
  end loop;
  pl := jsonb_build_object('title', left(s.title, 100), 'groupCount', ng, 'slotCount', 5, 'groups', grp, 'slots', slots);
  -- Trenner nur mitschicken, wenn es Kategorien gibt oder bei Raid-Helper welche stehen (die werden so ersetzt bzw. entfernt)
  if jsonb_array_length(dvs) > 0 or jsonb_array_length(public.nexloot_rh_arr(cr->'dividers')) > 0 then
    pl := pl || jsonb_build_object('dividers', dvs);
  end if;
  return jsonb_build_object(
    'payload', pl,
    'nouser', to_jsonb(nouser), 'nosignup', to_jsonb(nosign), 'skipped', to_jsonb(noclass), 'guessed', to_jsonb(guessed));
end $function$;
revoke all on function public.nexloot_rh_build(p_guild text, s nexloot_setups, ev jsonb, cr jsonb) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_rh_build(p_guild text, s nexloot_setups, ev jsonb, cr jsonb) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_rh_call(p_method text, p_path text, p_body jsonb DEFAULT NULL::jsonb, p_headers jsonb DEFAULT NULL::jsonb, p_tries integer DEFAULT 3, p_direct boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  k text := public.nexloot_rh_secret('raidhelper_key');
  m text := upper(p_method);
  n int := greatest(1, least(coalesce(p_tries, 3), 3));
  relay text;
  hs http_header[];
  r http_response;
  j jsonb;
  h record;
  t int;
begin
  if k is null then
    raise exception 'NexLoot: Raid-Helper ist noch nicht eingerichtet - in Supabase fehlt im Vault der API-Key (raidhelper_key)';
  end if;
  if m <> 'GET' and not coalesce(p_direct, false) then
    relay := public.nexloot_rh_relay();
    if relay is not null then
      return public.nexloot_rh_via(relay, m, p_path, p_body, k, n);
    end if;
  end if;
  hs := array[http_header('Authorization', k)];
  for h in select x.key, x.value from jsonb_each_text(coalesce(p_headers, '{}'::jsonb)) x loop
    hs := hs || http_header(h.key, h.value);
  end loop;
  -- Daten gleich mitschicken: ohne "Expect: 100-continue" (das hängt curl bei PATCH sonst von selbst an)
  if p_body is not null and not (coalesce(p_headers, '{}'::jsonb) ? 'Expect') then
    hs := hs || http_header('Expect', '');
  end if;
  begin perform http_set_curlopt('CURLOPT_TIMEOUT_MS', '15000'); exception when others then null; end;
  for t in 1..n loop
    begin
      r := http((m, 'https://raid-helper.xyz/api/v4' || p_path, hs,
                 case when p_body is null then null else 'application/json; charset=utf-8' end,
                 case when p_body is null then null else p_body::text end)::http_request);
      exit;
    exception when others then
      -- bricht die Verbindung ab: noch einmal mit frischer Verbindung. Eine Ankündigung (POST) nur, wenn gar keine
      -- Verbindung zustande kam - sonst stünde sie womöglich doppelt in Discord.
      if t = n or (m = 'POST' and sqlerrm !~* '(could not resolve|couldn''t connect|failed to connect|connection refused|connection timed out|ssl connect)') then
        raise exception 'NexLoot: Raid-Helper ist gerade nicht erreichbar (% %: %)', m, p_path, left(sqlerrm, 160);
      end if;
      begin perform http_reset_curlopt(); exception when others then null; end;
      begin perform http_set_curlopt('CURLOPT_TIMEOUT_MS', '15000'); exception when others then null; end;
      perform pg_sleep(0.5 * t);
    end;
  end loop;
  begin j := r.content::jsonb; exception when others then j := jsonb_build_object('reason', left(coalesce(r.content, ''), 200)); end;
  return jsonb_build_object('status', r.status, 'body', j);
end $function$;
revoke all on function public.nexloot_rh_call(p_method text, p_path text, p_body jsonb, p_headers jsonb, p_tries integer, p_direct boolean) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_rh_call(p_method text, p_path text, p_body jsonb, p_headers jsonb, p_tries integer, p_direct boolean) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_rh_char_class(p_guild text, p_char text)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((select m.class from public.nexloot_members m where m.guild = p_guild and m.name = p_char),
                  (select st.data->'classes'->>p_char from public.nexloot_state st where st.guild = p_guild))
$function$;
revoke all on function public.nexloot_rh_char_class(p_guild text, p_char text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_rh_char_class(p_guild text, p_char text) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_rh_check(p_setup bigint DEFAULT NULL::bigint, p_project text DEFAULT NULL::text)
 RETURNS TABLE(schritt text, ergebnis text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  st public.nexloot_setups;
  ev jsonb := '{}'::jsonb;
  cr jsonb;
  b jsonb;
  pl jsonb;
  res jsonb;
  t record;
  relay text;
  r http_response;
  j jsonb;
begin
  select * into st from public.nexloot_setups x
   where x.rh_event is not null and x.status <> 'deleted' and (p_setup is null or x.id = p_setup)
   order by x.updated_at desc limit 1;
  schritt := '0 Setup';
  if not found then ergebnis := 'kein Setup mit Raid-Helper-Event gefunden'; return next; return; end if;
  ergebnis := st.title || ' (Nr. ' || st.id || ', ' || st.status || ', Event ' || st.rh_event || ')';
  return next;
  schritt := '1 Event lesen';
  begin
    res := public.nexloot_rh_call('GET', '/events/' || st.rh_event, null, null, 1);
    if public.nexloot_rh_okay(res) then ev := res->'body'; end if;
    ergebnis := (res->>'status') || case when public.nexloot_rh_okay(res) then ' ok, ' || jsonb_array_length(public.nexloot_rh_arr(ev->'signUps')) || ' Anmeldungen'
                                         else ' ' || left(coalesce(res->'body'->>'reason', ''), 200) end;
  exception when others then ergebnis := 'Fehler: ' || left(sqlerrm, 250);
  end;
  return next;
  perform pg_sleep(1);
  schritt := '2 Komposition lesen';
  begin
    res := public.nexloot_rh_call('GET', '/comps/' || st.rh_event, null, null, 1);
    if public.nexloot_rh_okay(res) then cr := res->'body'; end if;
    ergebnis := (res->>'status') || case when public.nexloot_rh_okay(res) then ' ok, ' || jsonb_array_length(public.nexloot_rh_arr(cr->'slots')) || ' Plätze belegt'
                                         else ' ' || left(coalesce(res->'body'->>'reason', ''), 200) end;
  exception when others then ergebnis := 'Fehler: ' || left(sqlerrm, 250);
  end;
  return next;
  b := public.nexloot_rh_build(st.guild, st, ev, cr);
  pl := b->'payload';
  schritt := '3 Plätze';
  ergebnis := jsonb_array_length(pl->'slots') || ': ' ||
    coalesce((select string_agg((y.x->>'name') || ' ' || coalesce(y.x->>'className', '-') || '/' || coalesce(y.x->>'specName', '-') ||
                                case when y.x ? 'userId' then '' else ' (ohne Discord)' end, ', ' order by y.i)
                from jsonb_array_elements(pl->'slots') with ordinality as y(x, i)), '') ||
    case when jsonb_array_length(b->'skipped') > 0 then ' | ohne Klasse, nicht gesendet: ' || (select string_agg(z.v, ', ') from jsonb_array_elements_text(b->'skipped') as z(v)) else '' end ||
    case when jsonb_array_length(b->'guessed') > 0 then ' | Spec geraten: ' || (select string_agg(z.v, ', ') from jsonb_array_elements_text(b->'guessed') as z(v)) else '' end;
  return next;
  relay := public.nexloot_rh_relay(p_project);
  schritt := '4 Ändern direkt: nur Titel';
  perform pg_sleep(1);
  begin
    res := public.nexloot_rh_call('PATCH', '/comps/' || st.rh_event, jsonb_build_object('title', coalesce(cr->>'title', left(st.title, 100))), null, 1, true);
    ergebnis := (res->>'status') || case when public.nexloot_rh_okay(res) then ' ok' else ' ' || left(coalesce(res->'body'->>'reason', ''), 200) end;
  exception when others then
    ergebnis := 'Fehler: ' || left(regexp_replace(sqlerrm, '^NexLoot: Raid-Helper ist gerade nicht erreichbar \(PATCH /comps/\d+: ', '('), 250);
  end;
  return next;
  if relay is null then
    schritt := '5 Edge Function';
    ergebnis := 'Adresse unbekannt - so aufrufen: select * from nexloot_rh_check(null, ''https://<projekt>.supabase.co'');';
    return next;
    return;
  end if;
  schritt := '5 Edge Function: Verbindung zu Raid-Helper';
  begin
    r := http(('POST', relay, array[http_header('Expect', '')], 'application/json', '{"test": true}')::http_request);
    begin j := r.content::jsonb; exception when others then j := null; end;
    ergebnis := case
      when r.status = 404 and (j is null or not (j ? 'test')) then 'fehlt noch (in Supabase unter Edge Functions anlegen: nexloot-raidhelper)'
      when r.status in (401, 403) then 'lässt den Aufruf nicht zu - bei der Funktion "Verify JWT" ausschalten (' || left(coalesce(j->>'msg', j->>'message', r.content, ''), 80) || ')'
      when j ? 'test' then case when (j->>'status')::int between 200 and 499 then 'ok, Raid-Helper antwortet (' || (j->>'status') || ' in ' || (j->>'ms') || ' ms)'
                                else 'Raid-Helper antwortet ' || (j->>'status') end
      else 'Fehler ' || r.status || ': ' || left(coalesce(j->>'error', r.content, ''), 200) end;
  exception when others then ergebnis := 'Fehler: ' || left(sqlerrm, 250);
  end;
  return next;
  for t in select * from (values
      (6, 'Ändern über die Edge Function: nur Titel', jsonb_build_object('title', coalesce(cr->>'title', left(st.title, 100)))),
      (7, 'Ändern über die Edge Function: alle Plätze', pl)) as v(nr, was, body)
  loop
    schritt := t.nr || ' ' || t.was;
    if t.nr = 7 and jsonb_array_length(pl->'slots') = 0 then
      ergebnis := 'übersprungen (keine Plätze)';
    else
      perform pg_sleep(1);
      begin
        res := public.nexloot_rh_via(relay, 'PATCH', '/comps/' || st.rh_event, t.body, public.nexloot_rh_secret('raidhelper_key'), 1);
        ergebnis := (res->>'status') || case when public.nexloot_rh_okay(res) then ' ok' else ' ' || left(coalesce(res->'body'->>'reason', res->'body'->>'message', ''), 200) end;
      exception when others then
        ergebnis := 'Fehler: ' || left(regexp_replace(sqlerrm, '^NexLoot: ', ''), 250);
      end;
    end if;
    return next;
  end loop;
end $function$;
revoke all on function public.nexloot_rh_check(p_setup bigint, p_project text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_rh_check(p_setup bigint, p_project text) to service_role;

-- ---- Funktionen 3/4
set check_function_bodies = off;
set client_min_messages = warning;
CREATE OR REPLACE FUNCTION public.nexloot_rh_class_key(p_name text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select k from unnest(array['WARRIOR', 'PALADIN', 'HUNTER', 'ROGUE', 'PRIEST', 'SHAMAN', 'MAGE', 'WARLOCK', 'DRUID',
                             'DEATHKNIGHT', 'MONK', 'DEMONHUNTER', 'EVOKER']) k
   where public.nexloot_rh_norm(p_name) = any(public.nexloot_rh_cls_names(k)) limit 1
$function$;
revoke all on function public.nexloot_rh_class_key(p_name text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_rh_class_key(p_name text) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_rh_cls_names(p_cls text)
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select case p_cls
    when 'WARRIOR' then array['warrior', 'krieger'] when 'PALADIN' then array['paladin'] when 'HUNTER' then array['hunter', 'jager', 'jaeger']
    when 'ROGUE' then array['rogue', 'schurke'] when 'PRIEST' then array['priest', 'priester'] when 'SHAMAN' then array['shaman', 'schamane']
    when 'MAGE' then array['mage', 'magier'] when 'WARLOCK' then array['warlock', 'hexenmeister'] when 'DRUID' then array['druid', 'druide']
    when 'DEATHKNIGHT' then array['deathknight', 'dk', 'todesritter'] when 'MONK' then array['monk', 'monch', 'moench']
    when 'DEMONHUNTER' then array['demonhunter', 'dh', 'damonenjager'] when 'EVOKER' then array['evoker', 'rufer']
    else array[]::text[] end
$function$;
revoke all on function public.nexloot_rh_cls_names(p_cls text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_rh_cls_names(p_cls text) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_rh_comp(p_guild text, p_event text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  res jsonb;
  cr jsonb;
  out jsonb := '[]'::jsonb;
  used text[] := '{}';
  x record;
  ch text;
  wcls text;
  did text;
  cats jsonb;
begin
  perform public.nexloot_need_officer(p_guild);
  if coalesce(p_event, '') !~ '^\d{5,25}$' then raise exception 'NexLoot: ungültiges Raid-Helper-Event'; end if;
  res := public.nexloot_rh_call('GET', '/comps/' || p_event);
  if coalesce((res->>'status')::int, 0) = 404 or coalesce(res->'body'->>'reason', '') ~* 'unknown comp' then
    raise exception 'NexLoot: Raid-Helper hat für dieses Event noch keine Komposition';
  end if;
  cr := public.nexloot_rh_need(res, 'Komposition');
  for x in select t.v,
                  coalesce(nullif(substring(t.v->>'groupNumber' from '^\d+'), '')::int, 0) as g,
                  coalesce(nullif(substring(t.v->>'slotNumber' from '^\d+'), '')::int, 0) as s
             from jsonb_array_elements(public.nexloot_rh_arr(cr->'slots')) as t(v)
            order by 2, 3
  loop
    ch := null;
    did := nullif(btrim(coalesce(x.v->>'userId', '')), '');
    wcls := public.nexloot_rh_wow_class(x.v->>'className', x.v->>'specName');
    if did is not null then
      select l.char_name into ch from public.nexloot_links l
       where l.guild = p_guild and l.discord_id = did and not (l.char_name = any(used))
       order by coalesce(wcls is not null and public.nexloot_rh_char_class(p_guild, l.char_name) = wcls, false) desc, l.fav desc, l.char_name
       limit 1;
    end if;
    if ch is null and coalesce(btrim(x.v->>'name'), '') <> '' then
      -- ohne (passende) Discord-Verknüpfung: ein Charakter der Gilde mit genau diesem Namen
      select m.name into ch from public.nexloot_members m
       where m.guild = p_guild and lower(m.name) = lower(btrim(x.v->>'name')) and not (m.name = any(used))
       limit 1;
    end if;
    if ch is not null then used := used || ch; end if;
    out := out || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('group', x.g, 'slot', x.s, 'name', coalesce(nullif(btrim(x.v->>'name'), ''), '?'),
             'char', ch, 'cls', x.v->>'className', 'spec', x.v->>'specName', 'confirmed', x.v->>'isConfirmed', 'linked', did is not null)));
  end loop;
  -- 0.41: Trenner (Überschriften wie "Gruppe 1" oder "Austausch-/Ersatzleute") -> Kategorien der Webapp: vor welcher Gruppe
  -- (gezählt nach Position: so viele Gruppen stehen davor) und Name
  select coalesce(jsonb_agg(jsonb_build_object(
           'g', (select count(*) from jsonb_array_elements(public.nexloot_rh_arr(cr->'groups')) as gg(v)
                  where coalesce(nullif(substring(gg.v->>'position' from '^\d+'), '')::int, 0) < d.dp),
           'n', left(btrim(d.v->>'name'), 40)) order by d.dp, d.ix), '[]'::jsonb)
    into cats
    from (select t.v, t.ix, coalesce(nullif(substring(t.v->>'position' from '^\d+'), '')::int, 0) as dp
            from jsonb_array_elements(public.nexloot_rh_arr(cr->'dividers')) with ordinality as t(v, ix)) d
   where coalesce(btrim(d.v->>'name'), '') <> '';
  return jsonb_build_object('title', cr->>'title', 'groupCount', cr->'groupCount', 'slotCount', cr->'slotCount', 'slots', out, 'cats', cats);
end $function$;
revoke all on function public.nexloot_rh_comp(p_guild text, p_event text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_rh_comp(p_guild text, p_event text) to authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_rh_event(p_guild text, p_event text, p_fresh boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare ev jsonb;
begin
  perform public.nexloot_need_officer(p_guild);
  ev := public.nexloot_rh_event_data(p_guild, p_event, p_fresh);
  return jsonb_build_object('id', ev->>'id', 'title', ev->>'title', 'start', nullif(substring(ev->>'startTime' from '^\d+'), '')::bigint,
    'channel', ev->>'channelId', 'channelName', ev->>'channelName', 'signups', public.nexloot_rh_signups(p_guild, ev));
end $function$;
revoke all on function public.nexloot_rh_event(p_guild text, p_event text, p_fresh boolean) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_rh_event(p_guild text, p_event text, p_fresh boolean) to authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_rh_event_data(p_guild text, p_event text, p_fresh boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  c public.nexloot_rh_cache;
  b jsonb;
begin
  if coalesce(p_event, '') !~ '^\d{5,25}$' then raise exception 'NexLoot: ungültiges Raid-Helper-Event'; end if;
  select * into c from public.nexloot_rh_cache where guild = p_guild and event_id = p_event;
  if found and not coalesce(p_fresh, false) and c.at > now() - interval '60 seconds' then return c.data; end if;
  b := public.nexloot_rh_need(public.nexloot_rh_call('GET', '/events/' || p_event), 'Event');
  insert into public.nexloot_rh_cache (guild, event_id, data, at) values (p_guild, p_event, b, now())
    on conflict (guild, event_id) do update set data = excluded.data, at = excluded.at;
  delete from public.nexloot_rh_cache where at < now() - interval '2 days';
  return b;
end $function$;
revoke all on function public.nexloot_rh_event_data(p_guild text, p_event text, p_fresh boolean) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_rh_event_data(p_guild text, p_event text, p_fresh boolean) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_rh_events(p_guild text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  now_s bigint := (extract(epoch from now()))::bigint;
  b jsonb;
begin
  perform public.nexloot_need_officer(p_guild);
  b := public.nexloot_rh_need(public.nexloot_rh_call('GET', '/servers/' || public.nexloot_rh_server() || '/events', null,
         jsonb_build_object('StartTimeFilter', (now_s - 6 * 3600)::text)), 'Events');
  return jsonb_build_object(
    'events', coalesce((select jsonb_agg(t.e order by (t.e->>'start')::bigint nulls last, t.e->>'id') from (
        select jsonb_build_object('id', x.v->>'id', 'title', coalesce(nullif(x.v->>'title', ''), nullif(x.v->>'displayTitle', ''), '?'),
                 'start', nullif(substring(x.v->>'startTime' from '^\d+'), '')::bigint, 'channel', x.v->>'channelId', 'channelName', x.v->>'channelName',
                 'signups', coalesce(nullif(substring(x.v->>'signUpCount' from '^\d+'), '')::int, jsonb_array_length(public.nexloot_rh_arr(x.v->'signUps')))) as e
          from jsonb_array_elements(public.nexloot_rh_arr(b->'postedEvents')) as x(v)
         where x.v->>'id' ~ '^\d{5,25}$'
           and coalesce(nullif(substring(x.v->>'startTime' from '^\d+'), '')::bigint, now_s) > now_s - 6 * 3600
         order by nullif(substring(x.v->>'startTime' from '^\d+'), '')::bigint nulls last limit 40) t), '[]'::jsonb),
    'linked', coalesce((select jsonb_object_agg(s.rh_event, s.id) from public.nexloot_setups s
                         where s.guild = p_guild and s.rh_event is not null and s.status <> 'deleted'), '{}'::jsonb));
end $function$;
revoke all on function public.nexloot_rh_events(p_guild text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_rh_events(p_guild text) to authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_rh_kind(p_cls text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select case public.nexloot_rh_norm(p_cls) when 'absence' then 'absent' when 'tentative' then 'tentative' when 'late' then 'late'
    when 'bench' then 'bench' else 'ok' end
$function$;
revoke all on function public.nexloot_rh_kind(p_cls text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_rh_kind(p_cls text) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_rh_need(p_res jsonb, p_what text)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
AS $function$
declare
  st int := coalesce((p_res->>'status')::int, 0);
  why text := coalesce(p_res->'body'->>'reason', p_res->'body'->>'message', p_res->'body'->>'error', 'Fehler ' || st);
begin
  if public.nexloot_rh_okay(p_res) then return p_res->'body'; end if;
  if st in (401, 403) and why ~* '(auth|api ?key|token)' then
    raise exception 'NexLoot: Raid-Helper lehnt den API-Key ab - in Discord mit /apikey prüfen und im Vault neu eintragen';
  end if;
  raise exception 'NexLoot: Raid-Helper (%): %', p_what, left(why, 200);
end $function$;
revoke all on function public.nexloot_rh_need(p_res jsonb, p_what text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_rh_need(p_res jsonb, p_what text) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_rh_norm(t text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select regexp_replace(lower(translate(coalesce(t, ''), 'ÄÖÜäöüß', 'AOUaous')), '[^a-z]', '', 'g')
$function$;
revoke all on function public.nexloot_rh_norm(t text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_rh_norm(t text) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_rh_okay(p_res jsonb)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select coalesce((p_res->>'status')::int, 0) between 200 and 299 and coalesce(p_res->'body'->>'status', '') <> 'failed'
$function$;
revoke all on function public.nexloot_rh_okay(p_res jsonb) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_rh_okay(p_res jsonb) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_rh_relay(p_project text DEFAULT NULL::text)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v text := public.nexloot_rh_secret('raidhelper_relay');
  iss text;
begin
  if v ~ '^https://' then return v; end if;
  if p_project ~ '^https://[A-Za-z0-9.-]+/?$' then return rtrim(p_project, '/') || '/functions/v1/nexloot-raidhelper'; end if;
  begin
    iss := nullif(current_setting('request.jwt.claims', true), '')::jsonb->>'iss';
  exception when others then iss := null;
  end;
  if iss ~ '^https://[A-Za-z0-9.-]+/auth/v1/?$' then
    return regexp_replace(iss, '/auth/v1/?$', '') || '/functions/v1/nexloot-raidhelper';
  end if;
  return null;
end $function$;
revoke all on function public.nexloot_rh_relay(p_project text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_rh_relay(p_project text) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_rh_secret(p_name text)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare v text;
begin
  begin
    execute 'select decrypted_secret from vault.decrypted_secrets where name = $1 limit 1' into v using p_name;
  exception when others then v := null;
  end;
  return nullif(btrim(coalesce(v, '')), '');
end $function$;
revoke all on function public.nexloot_rh_secret(p_name text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_rh_secret(p_name text) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_rh_send(p_guild text, p_id bigint, p_new_post boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  me public.nexloot_users;
  s public.nexloot_setups;
  ev jsonb;
  cr jsonb;
  b jsonb;
  res jsonb;
  ab jsonb;
  ann boolean;
  prem boolean := true;
  chan text;
  bench text;
begin
  me := public.nexloot_need_officer(p_guild);
  select * into s from public.nexloot_setups where id = p_id and guild = p_guild and status <> 'deleted' for update;
  if not found then raise exception 'NexLoot: Setup gibt es nicht mehr'; end if;
  if s.status <> 'published' then raise exception 'NexLoot: Erst veröffentlichen, dann an Raid-Helper senden'; end if;
  if s.rh_event is null then raise exception 'NexLoot: Das Setup hängt noch an keinem Raid-Helper-Event'; end if;
  -- Event mit Anmeldungen (höchstens eine Minute alt), bisherige Komposition
  ev := public.nexloot_rh_event_data(p_guild, s.rh_event, false);
  cr := public.nexloot_rh_call('GET', '/comps/' || s.rh_event);
  b := public.nexloot_rh_build(p_guild, s, ev, case when public.nexloot_rh_okay(cr) then cr->'body' else null end);
  res := public.nexloot_rh_call('PATCH', '/comps/' || s.rh_event, b->'payload');
  if not public.nexloot_rh_okay(res) and (b->'payload') ? 'dividers' and coalesce((res->>'status')::int, 0) in (400, 422) then
    -- 0.41: Trenner (Kategorien) abgelehnt - dann ohne sie (die Gruppen sind wichtiger)
    res := public.nexloot_rh_call('PATCH', '/comps/' || s.rh_event, (b->'payload') - 'dividers');
  end if;
  if not public.nexloot_rh_okay(res) and coalesce(res->'body'->>'reason', '') ~* 'unknown comp' then
    raise exception 'NexLoot: Raid-Helper hat für dieses Event noch keine Komposition - bei Raid-Helper einmal das Comp-Tool des Events öffnen, dann noch einmal senden';
  end if;
  perform public.nexloot_rh_need(res, 'Komposition');
  ann := coalesce(p_new_post, false) or s.rh_ann is distinct from s.rh_event;
  if ann then
    chan := coalesce(ev->>'channelId', '');
    if chan !~ '^\d{5,25}$' then raise exception 'NexLoot: Raid-Helper hat keinen Kanal für das Event geliefert'; end if;
    bench := (select string_agg(x.v, ', ') from jsonb_array_elements_text(public.nexloot_rh_arr(s.data->'bench')) as x(v));
    ab := jsonb_build_object('channelId', chan, 'mentions', 'signed', 'confirmation', 'updatingAndConfirming');
    if bench is not null then ab := ab || jsonb_build_object('description', left('Ersatzbank: ' || bench, 1500)); end if;
    res := public.nexloot_rh_call('POST', '/comps/' || s.rh_event || '/announcements', ab);
    if not public.nexloot_rh_okay(res) and coalesce(res->'body'->>'reason', '') ~* 'premium' then
      prem := false;  -- ohne Premium: ein einfacher Post (aktualisiert sich nicht)
      res := public.nexloot_rh_call('POST', '/comps/' || s.rh_event || '/announcements', ab - 'confirmation');
    end if;
    perform public.nexloot_rh_need(res, 'Ankündigung');
  end if;
  update public.nexloot_setups
     set rh_sent_at = (extract(epoch from now()))::bigint, rh_sent_rev = s.rev, rh_sent_by = me.name,
         rh_ann = case when ann and prem then s.rh_event when ann then null else rh_ann end
   where id = s.id;
  return jsonb_build_object('ok', true, 'posted', ann, 'premium', prem, 'slots', jsonb_array_length(b->'payload'->'slots'),
    'nouser', b->'nouser', 'nosignup', b->'nosignup', 'skipped', b->'skipped', 'guessed', b->'guessed');
end $function$;
revoke all on function public.nexloot_rh_send(p_guild text, p_id bigint, p_new_post boolean) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_rh_send(p_guild text, p_id bigint, p_new_post boolean) to authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_rh_server()
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare v text := public.nexloot_rh_secret('raidhelper_server');
begin
  if v is null or v !~ '^\d{5,25}$' then
    raise exception 'NexLoot: Raid-Helper ist noch nicht eingerichtet - in Supabase fehlt im Vault die Server-ID (raidhelper_server)';
  end if;
  return v;
end $function$;
revoke all on function public.nexloot_rh_server() from public, anon, authenticated, service_role;
grant execute on function public.nexloot_rh_server() to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_rh_signups(p_guild text, ev jsonb)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with su as (
    select x.v as s, x.v->>'userId' as did, coalesce(x.v->>'className', '') as cls, public.nexloot_rh_kind(x.v->>'className') as kind,
           public.nexloot_rh_wow_class(x.v->>'className', x.v->>'specName') as wcls,
           coalesce(nullif(substring(x.v->>'position' from '^\d+'), '')::int, 0) as pos
      from jsonb_array_elements(public.nexloot_rh_arr(ev->'signUps')) as x(v)
  ),
  ch as (
    select l.discord_id, l.char_name, l.fav, public.nexloot_rh_char_class(p_guild, l.char_name) as cls
      from public.nexloot_links l where l.guild = p_guild
  )
  select coalesce(jsonb_agg(jsonb_build_object('name', su.s->>'name', 'did', su.did, 'cls', su.cls, 'spec', su.s->>'specName', 'kind', su.kind,
           'pos', su.pos, 'chars', coalesce((
             select jsonb_agg(c.char_name order by c.char_name) from ch c
              where c.discord_id = su.did
                and (c.cls = su.wcls
                     or (not exists (select 1 from ch c2 where c2.discord_id = su.did and c2.cls = su.wcls)
                         and (c.fav or not exists (select 1 from ch c3 where c3.discord_id = su.did and c3.fav))))), '[]'::jsonb))
           order by su.pos, su.s->>'name'), '[]'::jsonb)
    from su
$function$;
revoke all on function public.nexloot_rh_signups(p_guild text, ev jsonb) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_rh_signups(p_guild text, ev jsonb) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_rh_spec_class(p_spec text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select case regexp_replace(lower(coalesce(p_spec, '')), '[^a-z0-9]', '', 'g')
    when 'arms' then 'WARRIOR' when 'fury' then 'WARRIOR' when 'protection' then 'WARRIOR'
    when 'holy1' then 'PALADIN' when 'protection1' then 'PALADIN' when 'retribution' then 'PALADIN'
    when 'beastmastery' then 'HUNTER' when 'marksmanship' then 'HUNTER' when 'survival' then 'HUNTER'
    when 'assassination' then 'ROGUE' when 'combat' then 'ROGUE' when 'subtlety' then 'ROGUE' when 'outlaw' then 'ROGUE'
    when 'discipline' then 'PRIEST' when 'holy' then 'PRIEST' when 'shadow' then 'PRIEST' when 'smite' then 'PRIEST'
    when 'elemental' then 'SHAMAN' when 'enhancement' then 'SHAMAN' when 'restoration1' then 'SHAMAN'
    when 'arcane' then 'MAGE' when 'fire' then 'MAGE' when 'frost' then 'MAGE'
    when 'affliction' then 'WARLOCK' when 'demonology' then 'WARLOCK' when 'destruction' then 'WARLOCK'
    when 'balance' then 'DRUID' when 'feral' then 'DRUID' when 'guardian' then 'DRUID' when 'restoration' then 'DRUID'
    else null end
$function$;
revoke all on function public.nexloot_rh_spec_class(p_spec text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_rh_spec_class(p_spec text) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_rh_spec_role(sp jsonb)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select case
    when public.nexloot_rh_norm(sp->>'roleName') like '%tank%' then 'T'
    when public.nexloot_rh_norm(sp->>'roleName') like '%heal%' then 'H'
    when public.nexloot_rh_norm(sp->>'roleName') ~ '(melee|ranged|dps|damage)' then 'D'
    when public.nexloot_rh_norm(sp->>'name') in ('protection', 'guardian', 'bear', 'blood', 'vengeance', 'brewmaster') then 'T'
    when public.nexloot_rh_norm(sp->>'name') in ('holy', 'restoration', 'discipline', 'resto', 'mistweaver', 'preservation') then 'H'
    when coalesce(sp->>'name', '') <> '' then 'D'
    else '' end
$function$;
revoke all on function public.nexloot_rh_spec_role(sp jsonb) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_rh_spec_role(sp jsonb) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_rh_top_tree(p_talents text)
 RETURNS integer
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select t.i::int from unnest(string_to_array(coalesce(p_talents, ''), '/')) with ordinality as t(v, i)
   where t.v ~ '^\d+$' and t.v::int > 0 order by t.v::int desc, t.i limit 1
$function$;
revoke all on function public.nexloot_rh_top_tree(p_talents text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_rh_top_tree(p_talents text) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_rh_tree_spec(p_cls text, p_tree integer)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select (case p_cls
    when 'WARRIOR' then array['Arms', 'Fury', 'Protection'] when 'PALADIN' then array['Holy1', 'Protection1', 'Retribution']
    when 'HUNTER' then array['Beastmastery', 'Marksmanship', 'Survival'] when 'ROGUE' then array['Assassination', 'Combat', 'Subtlety']
    when 'PRIEST' then array['Discipline', 'Holy', 'Shadow'] when 'SHAMAN' then array['Elemental', 'Enhancement', 'Restoration1']
    when 'MAGE' then array['Arcane', 'Fire', 'Frost'] when 'WARLOCK' then array['Affliction', 'Demonology', 'Destruction']
    when 'DRUID' then array['Balance', 'Feral', 'Restoration'] else null end)[p_tree]
$function$;
revoke all on function public.nexloot_rh_tree_spec(p_cls text, p_tree integer) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_rh_tree_spec(p_cls text, p_tree integer) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_rh_via(p_url text, p_method text, p_path text, p_body jsonb, p_key text, p_tries integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  hd jsonb;
  auth text;
  akey text;
  hs http_header[];
  r http_response;
  j jsonb;
  t int;
  n int := case when upper(p_method) = 'POST' then 1 else greatest(1, least(coalesce(p_tries, 2), 2)) end;
begin
  -- angemeldet wie in der Webapp (die Edge Function lässt nur angemeldete Aufrufe zu)
  begin
    hd := nullif(current_setting('request.headers', true), '')::jsonb;
  exception when others then hd := null;
  end;
  akey := hd->>'apikey';
  auth := coalesce(hd->>'authorization', 'Bearer ' || akey);
  hs := array[http_header('x-rh-key', p_key), http_header('Expect', '')];
  if auth is not null then hs := hs || http_header('Authorization', auth); end if;
  if akey is not null then hs := hs || http_header('apikey', akey); end if;
  begin perform http_set_curlopt('CURLOPT_TIMEOUT_MS', '15000'); exception when others then null; end;
  for t in 1..n loop
    begin
      r := http(('POST', p_url, hs, 'application/json',
                 jsonb_build_object('method', upper(p_method), 'path', p_path, 'body', coalesce(p_body, '{}'::jsonb))::text)::http_request);
      exit;
    exception when others then
      if t = n then
        raise exception 'NexLoot: Die Edge Function nexloot-raidhelper ist nicht erreichbar (%)', left(sqlerrm, 160);
      end if;
      perform pg_sleep(0.5);
    end;
  end loop;
  begin j := r.content::jsonb; exception when others then j := null; end;
  if jsonb_typeof(j) is distinct from 'object' then j := null; end if;
  if r.status = 404 and (j is null or not (j ? 'status')) then
    raise exception 'NexLoot: In Supabase fehlt noch die Edge Function nexloot-raidhelper (ANLEITUNG, Schritt 10)';
  end if;
  if r.status in (401, 403) and (j is null or not (j ? 'status')) then
    raise exception 'NexLoot: Die Edge Function nexloot-raidhelper lässt den Aufruf nicht zu (%)',
      left(coalesce(j->>'msg', j->>'message', j->>'error', r.content, ''), 160);
  end if;
  if j is null or j ? 'error' or not (j ? 'status') then
    raise exception 'NexLoot: Raid-Helper ist gerade nicht erreichbar (% % über die Edge Function: %)', upper(p_method), p_path,
      left(coalesce(j->>'error', r.content, ''), 160);
  end if;
  return jsonb_build_object('status', (j->>'status')::int, 'body', coalesce(j->'body', '{}'::jsonb));
end $function$;
revoke all on function public.nexloot_rh_via(p_url text, p_method text, p_path text, p_body jsonb, p_key text, p_tries integer) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_rh_via(p_url text, p_method text, p_path text, p_body jsonb, p_key text, p_tries integer) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_rh_wow_class(p_cls text, p_spec text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select coalesce(public.nexloot_rh_class_key(p_cls), public.nexloot_rh_spec_class(p_spec))
$function$;
revoke all on function public.nexloot_rh_wow_class(p_cls text, p_spec text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_rh_wow_class(p_cls text, p_spec text) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_role_set(p_guild text, p_discord_id text, p_role text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare me public.nexloot_users;
begin
  me := public.nexloot_need_officer(p_guild);
  if p_role not in ('member', 'officer') then raise exception 'NexLoot: ungültige Rolle'; end if;
  if p_discord_id = me.discord_id then raise exception 'NexLoot: die eigene Rolle kann man nicht ändern'; end if;
  update public.nexloot_users set role = p_role, unlocked_at = case when p_role = 'officer' then now() else unlocked_at end
    where guild = p_guild and discord_id = p_discord_id;
  return public.nexloot_admin(p_guild);
end $function$;
revoke all on function public.nexloot_role_set(p_guild text, p_discord_id text, p_role text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_role_set(p_guild text, p_discord_id text, p_role text) to authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_roster(p_guild text, p_members jsonb, p_at bigint, p_full boolean, p_by text, p_secret text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  m      jsonb;
  cur    public.nexloot_members%rowtype;
  nm     text;
  lvl    int;
  cls    text;
  ia     bigint;
  lo     bigint;
  lt     bigint;
  pr     jsonb;
  th     int;
  pl     int;
  newid  bigint;
  n      int := 0;
  out    jsonb := '[]'::jsonb;
begin
  perform public.nexloot_check(p_guild, p_secret);
  -- laden zwei Offiziere gleichzeitig hoch, wartet der zweite (sonst könnten zwei Spieler denselben Platz bekommen)
  perform pg_advisory_xact_lock(hashtext('nexloot_roster:' || p_guild));
  if p_members is null or jsonb_typeof(p_members) <> 'array' or p_at is null or p_at < 1 then
    raise exception 'NexLoot: ungültige Gildenliste';
  end if;
  if jsonb_array_length(p_members) > 2000 then raise exception 'NexLoot: Gildenliste zu lang'; end if;
  -- wer früher aufgestiegen ist, kommt zuerst dran (Platz bei Level 60)
  for m in select value from jsonb_array_elements(p_members)
      order by case when jsonb_typeof(value) = 'object' and (value->>'lt') ~ '^\d{1,12}$' then (value->>'lt')::bigint end nulls last loop
    if jsonb_typeof(m) <> 'object' then continue; end if;
    nm := btrim(coalesce(m->>'n', ''));
    if nm = '' or length(nm) > 64 then continue; end if;
    lvl := case when (m->>'l') ~ '^\d{1,3}$' then least((m->>'l')::int, 100) else 0 end;
    cls := case when (m->>'c') ~ '^[A-Z]{2,20}$' then m->>'c' end;
    lo  := case when (m->>'lo') ~ '^\d{1,12}$' then (m->>'lo')::bigint end;
    ia  := case when (m->>'ia') ~ '^\d{1,12}$' then (m->>'ia')::bigint end;
    pr  := case when jsonb_typeof(m->'p') = 'object' then m->'p' end;
    lt  := case when (m->>'lt') ~ '^\d{1,12}$' then (m->>'lt')::bigint end;
    if lt is not null and (lt > p_at or lt < p_at - 30 * 86400) then lt := null; end if;
    n := n + 1;
    select * into cur from public.nexloot_members where guild = p_guild and name = nm for update;
    if not found then
      -- zum ersten Mal gesehen: nur merken (kein Meilenstein für das, was schon vorher erreicht war)
      insert into public.nexloot_members (guild, name, level, class, rank, rank_index, online, last_seen,
          role, talents, spec, profs, info_at, in_guild, first_seen, seen_at)
        values (p_guild, nm, lvl, cls, left(m->>'r', 40), case when (m->>'ri') ~ '^\d{1,2}$' then (m->>'ri')::int end,
          coalesce(m->>'on' in ('true', '1'), false), lo,
          case when (m->>'ro') in ('T', 'H', 'D') then m->>'ro' end, left(m->>'t', 20), left(m->>'sp', 40), pr, ia,
          true, p_at, p_at);
      continue;
    end if;
    -- neuer Charakter mit demselben Namen (Beta -> Live, gelöscht und neu erstellt): das Level fällt auf 1-5.
    -- Dann gilt das neue Level (Meilensteine bleiben, wie sie sind).
    if lvl between 1 and 5 and cur.level >= lvl + 5 and p_at > cur.seen_at then
      update public.nexloot_members set level = lvl, first_seen = p_at where guild = p_guild and name = nm;
      cur.level := lvl;
    end if;
    if lvl > cur.level and cur.level > 0 then
      foreach th in array array[40, 45, 60] loop
        if cur.level < th and lvl >= th then
          pl := null;
          if th = 60 then
            select count(*) + 1 into pl from public.nexloot_milestones where guild = p_guild and kind = 'level' and value = 60;
          end if;
          newid := null;
          insert into public.nexloot_milestones (guild, name, kind, value, place, class, at)
            values (p_guild, nm, 'level', th, pl, coalesce(cls, cur.class), coalesce(lt, p_at))
            on conflict (guild, name, kind, value) do nothing
            returning id into newid;
          if newid is not null then
            out := out || jsonb_build_array(jsonb_build_object('id', newid, 'name', nm, 'kind', 'level', 'value', th, 'place', pl,
              'class', coalesce(cls, cur.class), 'at', coalesce(lt, p_at)));
          end if;
        end if;
      end loop;
    end if;
    update public.nexloot_members set
        level      = greatest(level, lvl),
        class      = coalesce(cls, class),
        rank       = case when p_at >= seen_at then coalesce(left(m->>'r', 40), rank) else rank end,
        rank_index = case when p_at >= seen_at and (m->>'ri') ~ '^\d{1,2}$' then (m->>'ri')::int else rank_index end,
        online     = case when p_at >= seen_at then coalesce(m->>'on' in ('true', '1'), false) else online end,
        last_seen  = greatest(coalesce(last_seen, 0), coalesce(lo, 0)),
        in_guild   = case when p_at >= seen_at then true else in_guild end,
        role       = case when ia is not null and ia > coalesce(info_at, 0) then
                       case when (m->>'ro') in ('T', 'H', 'D') then m->>'ro' end else role end,
        talents    = case when ia is not null and ia > coalesce(info_at, 0) then left(m->>'t', 20) else talents end,
        spec       = case when ia is not null and ia > coalesce(info_at, 0) then left(m->>'sp', 40) else spec end,
        profs      = case when ia is not null and ia > coalesce(info_at, 0) then pr else profs end,
        info_at    = greatest(coalesce(info_at, 0), coalesce(ia, 0)),
        seen_at    = greatest(seen_at, p_at)
      where guild = p_guild and name = nm;
  end loop;
  if p_full then
    -- vollständige Liste: wer darin fehlt (und nicht später gesehen wurde), ist nicht mehr in der Gilde
    update public.nexloot_members set in_guild = false, online = false
      where guild = p_guild and in_guild and seen_at < p_at;
  end if;
  return jsonb_build_object('ok', true, 'members', n, 'milestones', out);
end $function$;
revoke all on function public.nexloot_roster(p_guild text, p_members jsonb, p_at bigint, p_full boolean, p_by text, p_secret text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_roster(p_guild text, p_members jsonb, p_at bigint, p_full boolean, p_by text, p_secret text) to anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_setup_claim(p_guild text, p_hook text, p_by text, p_secret text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  now_s bigint := (extract(epoch from now()))::bigint;
  l jsonb;
  names text[];
begin
  perform public.nexloot_check(p_guild, p_secret);
  with c as (
    update public.nexloot_setups s set dc_claim = now_s
     where s.id in (select x.id from public.nexloot_setups x
                     where x.guild = p_guild and coalesce(x.dc_claim, 0) < now_s - 120
                       and (x.dc_msg is null or x.dc_hook is null or x.dc_hook = coalesce(p_hook, '') or coalesce(x.dc_at, 0) < now_s - 900)
                       and ((x.status = 'published' and x.rh_event is null and (x.dc_msg is null or coalesce(x.dc_rev, 0) < x.rev)
                             and (x.starts_at is null or x.starts_at > now_s - 6 * 3600))
                            or (x.status <> 'published' and x.dc_msg is not null)
                            or (x.status = 'published' and x.rh_event is not null and x.dc_msg is not null)
                            or x.status = 'deleted')
                     order by x.updated_at, x.id limit 5
                     for update skip locked)
    returning s.id, s.rev, s.title, s.size, s.starts_at, s.status, s.data, s.updated_by, s.updated_at, s.dc_msg, s.dc_hook, s.rh_event
  )
  -- an ein Raid-Helper-Event gehängt: Raid-Helper postet, die eigene Nachricht wird entfernt (Status "raidhelper")
  select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'rev', c.rev, 'title', c.title, 'size', c.size, 'starts_at', c.starts_at,
           'status', case when c.status = 'published' and c.rh_event is not null then 'raidhelper' else c.status end, 'data', c.data, 'by', c.updated_by, 'at', (extract(epoch from c.updated_at))::bigint,
           'msg', c.dc_msg, 'hook', c.dc_hook) order by c.updated_at, c.id), '[]'::jsonb)
    into l from c;
  select coalesce(array_agg(distinct n), '{}'::text[]) into names
    from jsonb_array_elements(l) e, unnest(public.nexloot_setup_names(e->'data')) n;
  -- ids: Discord-Konten der Charaktere (für @-Erwähnungen; nur wer in der Webapp verknüpft ist)
  return jsonb_build_object('jobs', l, 'people', public.nexloot_setup_people(p_guild, names),
    'ids', coalesce((select jsonb_object_agg(k.char_name, k.discord_id) from public.nexloot_links k
                      where k.guild = p_guild and k.char_name = any(names)), '{}'::jsonb),
    'emojis', public.nexloot_dc_emojis_of(p_guild));
end $function$;
revoke all on function public.nexloot_setup_claim(p_guild text, p_hook text, p_by text, p_secret text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_setup_claim(p_guild text, p_hook text, p_by text, p_secret text) to anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_setup_delete(p_guild text, p_id bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  me public.nexloot_users;
  now_s bigint := (extract(epoch from now()))::bigint;
begin
  me := public.nexloot_need_officer(p_guild);
  -- steht das Setup (gleich) in Discord und ist der Raid nicht lange vorbei: nur als gelöscht markieren -
  -- die Companion-App entfernt die Nachricht und dann die Zeile
  update public.nexloot_setups set status = 'deleted', rev = rev + 1, updated_by = me.name, updated_at = now()
   where id = p_id and guild = p_guild and status <> 'deleted'
     and (dc_msg is not null or coalesce(dc_claim, 0) > now_s - 120)
     and (starts_at is null or starts_at > now_s - 12 * 3600);
  if not found then
    delete from public.nexloot_setups where id = p_id and guild = p_guild and status <> 'deleted';
  end if;
  return jsonb_build_object('ok', true);
end $function$;
revoke all on function public.nexloot_setup_delete(p_guild text, p_id bigint) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_setup_delete(p_guild text, p_id bigint) to authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_setup_done(p_guild text, p_id bigint, p_rev integer, p_msg text, p_hook text, p_by text, p_secret text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  s public.nexloot_setups;
begin
  perform public.nexloot_check(p_guild, p_secret);
  if p_msg is not null and p_msg !~ '^\d{1,25}$' then raise exception 'NexLoot: ungültige Discord-Nachricht'; end if;
  if p_hook is not null and p_hook !~ '^\d{1,25}$' then raise exception 'NexLoot: ungültiger Webhook'; end if;
  select * into s from public.nexloot_setups where id = p_id and guild = p_guild for update;
  if not found then return jsonb_build_object('ok', true, 'gone', true); end if;
  if p_msg is null and s.status = 'deleted' then
    delete from public.nexloot_setups where id = p_id;
    return jsonb_build_object('ok', true, 'deleted', true);
  end if;
  update public.nexloot_setups
     set dc_msg = p_msg, dc_hook = case when p_msg is null then null else p_hook end,
         dc_rev = case when p_msg is null then null else p_rev end,
         dc_at = (extract(epoch from now()))::bigint, dc_by = left(coalesce(p_by, ''), 64), dc_claim = null
   where id = p_id;
  return jsonb_build_object('ok', true);
end $function$;
revoke all on function public.nexloot_setup_done(p_guild text, p_id bigint, p_rev integer, p_msg text, p_hook text, p_by text, p_secret text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_setup_done(p_guild text, p_id bigint, p_rev integer, p_msg text, p_hook text, p_by text, p_secret text) to anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_setup_names(d jsonb)
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select coalesce(array_agg(distinct x), '{}'::text[]) from (
    select jsonb_array_elements_text(g) x
      from jsonb_array_elements(case when jsonb_typeof(d->'groups') = 'array' then d->'groups' else '[]'::jsonb end) g
     where jsonb_typeof(g) = 'array'
    union all select jsonb_array_elements_text(case when jsonb_typeof(d->'bench') = 'array' then d->'bench' else '[]'::jsonb end)
    union all select jsonb_array_elements_text(case when jsonb_typeof(d->'out') = 'array' then d->'out' else '[]'::jsonb end)
  ) t
$function$;
revoke all on function public.nexloot_setup_names(d jsonb) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_setup_names(d jsonb) to anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_setup_people(p_guild text, p_names text[])
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with n as (select distinct x as name from unnest(coalesce(p_names, '{}'::text[])) x),
       st as (select data->'classes' as cl from public.nexloot_state where guild = p_guild),
       p as (select n.name, coalesce(m.class, (select st.cl->>n.name from st)) as c, m.role as r
               from n left join public.nexloot_members m on m.guild = p_guild and m.name = n.name)
  select coalesce(jsonb_object_agg(p.name, jsonb_strip_nulls(jsonb_build_object('c', p.c, 'r', p.r))), '{}'::jsonb)
    from p where p.c is not null or p.r is not null
$function$;
revoke all on function public.nexloot_setup_people(p_guild text, p_names text[]) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_setup_people(p_guild text, p_names text[]) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_setup_release(p_guild text, p_id bigint, p_secret text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  perform public.nexloot_check(p_guild, p_secret);
  update public.nexloot_setups set dc_claim = null where id = p_id and guild = p_guild;
  return jsonb_build_object('ok', true);
end $function$;
revoke all on function public.nexloot_setup_release(p_guild text, p_id bigint, p_secret text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_setup_release(p_guild text, p_id bigint, p_secret text) to anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_setup_rh_link(p_guild text, p_id bigint, p_event text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  me public.nexloot_users;
  v text := nullif(btrim(coalesce(p_event, '')), '');
  ev jsonb;
  srv text;
begin
  me := public.nexloot_need_officer(p_guild);
  if v is not null then
    if v !~ '^\d{5,25}$' then raise exception 'NexLoot: ungültiges Raid-Helper-Event'; end if;
    ev := public.nexloot_rh_event_data(p_guild, v, true);
    srv := public.nexloot_rh_secret('raidhelper_server');
    if srv is not null and coalesce(ev->>'serverId', srv) <> srv then
      raise exception 'NexLoot: Das Raid-Helper-Event gehört zu einem anderen Discord-Server';
    end if;
  end if;
  update public.nexloot_setups
     set rh_event = v,
         rh_ann = case when v is distinct from rh_event then null else rh_ann end,
         rh_sent_at = case when v is distinct from rh_event then null else rh_sent_at end,
         rh_sent_rev = case when v is distinct from rh_event then null else rh_sent_rev end,
         rh_sent_by = case when v is distinct from rh_event then null else rh_sent_by end
   where id = p_id and guild = p_guild and status <> 'deleted';
  if not found then raise exception 'NexLoot: Setup gibt es nicht mehr'; end if;
  return jsonb_build_object('ok', true, 'id', p_id, 'rh_event', v);
end $function$;
revoke all on function public.nexloot_setup_rh_link(p_guild text, p_id bigint, p_event text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_setup_rh_link(p_guild text, p_id bigint, p_event text) to authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_setup_save(p_guild text, p_id bigint, p_rev integer, p_title text, p_size integer, p_starts_at bigint, p_status text, p_data jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  me public.nexloot_users;
  s public.nexloot_setups;
  g jsonb;
begin
  me := public.nexloot_need_officer(p_guild);
  if btrim(coalesce(p_title, '')) = '' or length(p_title) > 80 then raise exception 'NexLoot: Titel fehlt oder ist zu lang'; end if;
  if p_size not in (5, 10, 20, 25, 40) then raise exception 'NexLoot: Raidgröße 5, 10, 20, 25 oder 40'; end if;
  if p_status not in ('draft', 'published') then raise exception 'NexLoot: ungültiger Status'; end if;
  if p_data is null or jsonb_typeof(p_data) <> 'object' or jsonb_typeof(coalesce(p_data->'groups', '[]'::jsonb)) <> 'array'
     or jsonb_array_length(coalesce(p_data->'groups', '[]'::jsonb)) > 8
     or not public.nexloot_names_ok(p_data->'bench', 100) or not public.nexloot_names_ok(p_data->'out', 200)
     or (p_data ? 'notes' and jsonb_typeof(p_data->'notes') <> 'object') or length(p_data::text) > 60000 then
    raise exception 'NexLoot: ungültiges Setup';
  end if;
  for g in select value from jsonb_array_elements(coalesce(p_data->'groups', '[]'::jsonb)) loop
    if not public.nexloot_names_ok(g, 5) then raise exception 'NexLoot: höchstens 5 Spieler pro Gruppe'; end if;
  end loop;
  if p_id is null then
    insert into public.nexloot_setups (guild, title, size, starts_at, status, data, created_by, updated_by)
      values (p_guild, btrim(p_title), p_size, p_starts_at, p_status, p_data, me.name, me.name)
      returning * into s;
  else
    select * into s from public.nexloot_setups where id = p_id and guild = p_guild for update;
    if not found or s.status = 'deleted' then raise exception 'NexLoot: Setup gibt es nicht mehr'; end if;
    if p_rev is not null and s.rev <> p_rev then
      raise exception 'NexLoot: % hat das Setup inzwischen geändert - bitte neu laden', coalesce(s.updated_by, 'jemand');
    end if;
    update public.nexloot_setups set title = btrim(p_title), size = p_size, starts_at = p_starts_at, status = p_status, data = p_data,
        rev = s.rev + 1, updated_by = me.name, updated_at = now()
      where id = p_id returning * into s;
  end if;
  return jsonb_build_object('id', s.id, 'title', s.title, 'size', s.size, 'starts_at', s.starts_at, 'status', s.status, 'data', s.data,
    'rev', s.rev, 'updated_by', s.updated_by, 'updated_at', s.updated_at);
end $function$;
revoke all on function public.nexloot_setup_save(p_guild text, p_id bigint, p_rev integer, p_title text, p_size integer, p_starts_at bigint, p_status text, p_data jsonb) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_setup_save(p_guild text, p_id bigint, p_rev integer, p_title text, p_size integer, p_starts_at bigint, p_status text, p_data jsonb) to authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_setup_session(p_guild text, p_id bigint, p_sess text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  me public.nexloot_users;
  v text := nullif(btrim(coalesce(p_sess, '')), '');
begin
  me := public.nexloot_need_officer(p_guild);
  if v is not null and v <> '-' and v !~ '^[^|]{1,64}\|\d{1,12}$' then raise exception 'NexLoot: ungültige Session'; end if;
  update public.nexloot_setups set sess = v where id = p_id and guild = p_guild and status <> 'deleted';
  if not found then raise exception 'NexLoot: Setup gibt es nicht mehr'; end if;
  return jsonb_build_object('ok', true, 'id', p_id, 'sess', v);
end $function$;
revoke all on function public.nexloot_setup_session(p_guild text, p_id bigint, p_sess text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_setup_session(p_guild text, p_id bigint, p_sess text) to authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_setups(p_guild text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin -- nexloot-schutz:mitglieder (nexloot_zugang.sql): Webapp nur für Mitglieder
  perform public.nexloot_view_need($1);
  return public.nexloot_setups__offen($1);
end $function$;
revoke all on function public.nexloot_setups(p_guild text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_setups(p_guild text) to anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_setups__offen(p_guild text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  off boolean := false;
  me record;
begin
  if auth.uid() is not null then
    begin
      select * into me from public.nexloot_my_discord();
      off := public.nexloot_is_officer(p_guild, me.did);
    exception when others then off := false;
    end;
  end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'title', s.title, 'size', s.size, 'starts_at', s.starts_at,
             'status', s.status, 'data', s.data, 'rev', s.rev, 'updated_by', s.updated_by, 'updated_at', s.updated_at,
             'discord', s.dc_msg is not null and s.dc_rev = s.rev, 'sess', s.sess,
             'rh_event', s.rh_event, 'rh_sent_at', s.rh_sent_at, 'rh_sent_rev', s.rh_sent_rev, 'rh_sent_by', s.rh_sent_by)
             order by s.starts_at nulls last, s.id)
           from public.nexloot_setups s
           where s.guild = p_guild and (s.status = 'published' or (off and s.status = 'draft'))
             and (s.starts_at is null or s.starts_at > (extract(epoch from now()))::bigint - 21 * 86400)), '[]'::jsonb);
end $function$;
revoke all on function public.nexloot_setups__offen(p_guild text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_setups__offen(p_guild text) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_setups_live(p_guild text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin -- nexloot-schutz:mitglieder (nexloot_zugang.sql): Webapp nur für Mitglieder
  perform public.nexloot_view_need($1);
  return public.nexloot_setups_live__offen($1);
end $function$;
revoke all on function public.nexloot_setups_live(p_guild text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_setups_live(p_guild text) to anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_setups_live__offen(p_guild text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  now_s bigint := (extract(epoch from now()))::bigint;
  l jsonb;
  ppl jsonb;
  names text[];
begin
  select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'rev', s.rev, 'title', s.title, 'size', s.size, 'starts_at', s.starts_at,
           'data', s.data, 'by', s.updated_by) order by s.starts_at nulls last, s.id), '[]'::jsonb)
    into l
    from (select * from public.nexloot_setups x
           where x.guild = p_guild and x.status = 'published' and (x.starts_at is null or x.starts_at > now_s - 12 * 3600)
           order by x.starts_at nulls last, x.id limit 8) s;
  select coalesce(array_agg(distinct n), '{}'::text[]) into names
    from jsonb_array_elements(l) e, unnest(public.nexloot_setup_names(e->'data')) n;
  ppl := public.nexloot_setup_people(p_guild, names);
  return jsonb_build_object('at', now_s, 'h', left(md5(l::text || ppl::text), 12), 'setups', l, 'people', ppl);
end $function$;
revoke all on function public.nexloot_setups_live__offen(p_guild text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_setups_live__offen(p_guild text) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_setups_live_app(p_guild text, p_secret text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  perform public.nexloot_app_enter(p_guild, p_secret);
  return public.nexloot_setups_live(p_guild);
end $function$;
revoke all on function public.nexloot_setups_live_app(p_guild text, p_secret text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_setups_live_app(p_guild text, p_secret text) to anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_setups_past(p_guild text, p_before bigint, p_limit integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin -- nexloot-schutz:mitglieder (nexloot_zugang.sql): Webapp nur für Mitglieder
  perform public.nexloot_view_need($1);
  return public.nexloot_setups_past__offen($1, $2, $3);
end $function$;
revoke all on function public.nexloot_setups_past(p_guild text, p_before bigint, p_limit integer) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_setups_past(p_guild text, p_before bigint, p_limit integer) to anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_setups_past__offen(p_guild text, p_before bigint, p_limit integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  now_s bigint := (extract(epoch from now()))::bigint;
  n int := least(greatest(coalesce(p_limit, 20), 1), 50);
  l jsonb;
begin
  select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'title', x.title, 'size', x.size, 'starts_at', x.starts_at, 'status', x.status,
           'data', x.data, 'rev', x.rev, 'updated_by', x.updated_by, 'updated_at', x.updated_at, 'sess', x.sess)
           order by x.starts_at desc, x.id desc), '[]'::jsonb)
    into l
    from (select * from public.nexloot_setups s
           where s.guild = p_guild and s.status = 'published' and s.starts_at is not null and s.starts_at < now_s - 6 * 3600
             and (p_before is null or s.starts_at < p_before)
           order by s.starts_at desc, s.id desc limit n + 1) x;
  return jsonb_build_object('list', coalesce((select jsonb_agg(t.e order by t.i) from jsonb_array_elements(l) with ordinality t(e, i)
                                              where t.i <= n), '[]'::jsonb),
                            'more', jsonb_array_length(l) > n);
end $function$;
revoke all on function public.nexloot_setups_past__offen(p_guild text, p_before bigint, p_limit integer) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_setups_past__offen(p_guild text, p_before bigint, p_limit integer) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_spec_default_set(p_guild text, p_name text, p_spec integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  me public.nexloot_users;
  n text := btrim(coalesce(p_name, ''));
  v jsonb;
begin
  me := public.nexloot_need_officer(p_guild);
  if n = '' or length(n) > 48 or n ~ '[[:cntrl:]]' then raise exception 'NexLoot: ungültiger Name'; end if;
  if p_spec is not null and (p_spec < 0 or p_spec > 9) then raise exception 'NexLoot: ungültiger Spec'; end if;
  select s.value into v from public.nexloot_settings s where s.guild = p_guild and s.key = 'spec_defaults' for update;
  v := coalesce(v, '{}'::jsonb) - n;
  if p_spec is not null then
    if (select count(*) from jsonb_object_keys(v)) >= 500 then raise exception 'NexLoot: höchstens 500 Standard-Specs'; end if;
    v := v || jsonb_build_object(n, p_spec);
  end if;
  insert into public.nexloot_settings (guild, key, value, updated_by, updated_at)
    values (p_guild, 'spec_defaults', v, me.name, now())
    on conflict (guild, key) do update set value = excluded.value, updated_by = excluded.updated_by, updated_at = now();
  return v;
end $function$;
revoke all on function public.nexloot_spec_default_set(p_guild text, p_name text, p_spec integer) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_spec_default_set(p_guild text, p_name text, p_spec integer) to authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_spec_defaults(p_guild text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.nexloot_view_need(p_guild);
  return coalesce((select s.value from public.nexloot_settings s where s.guild = p_guild and s.key = 'spec_defaults'), '{}'::jsonb);
end $function$;
revoke all on function public.nexloot_spec_defaults(p_guild text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_spec_defaults(p_guild text) to anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_speed(p_guild text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.nexloot_view_need(p_guild);
  return (select jsonb_strip_nulls(jsonb_build_object(
      'reg', upper(public.nexloot_wcl_cfg(p_guild)->>'region'),
      'g', max((t.v->>'g')::bigint),
      'at', (extract(epoch from max(t.at) filter (where t.k like 'b:%')))::bigint,
      'b', coalesce(jsonb_object_agg(substr(t.k, 3), t.v - 'g') filter (where t.k like 'b:%'), '{}'::jsonb),
      'z', coalesce(jsonb_object_agg(substr(t.k, 3), t.v) filter (where t.k like 'z:%'), '{}'::jsonb)))
    from public.nexloot_wcl_speed t where t.guild = p_guild and t.v ? 'w');
end $function$;
revoke all on function public.nexloot_speed(p_guild text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_speed(p_guild text) to anon, authenticated;
CREATE OR REPLACE FUNCTION public.nexloot_speed_ask(p_query text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare r jsonb; l jsonb;
begin
  r := public.nexloot_wcl_gql(p_query, '{}'::jsonb);
  if r ? 'relogin' then
    update public.nexloot_wcl_token set until = now() where id = 1;
    perform public.nexloot_wcl_token(true);
    r := public.nexloot_wcl_gql(p_query, '{}'::jsonb);
    if r ? 'relogin' then raise exception 'NexLoot: Warcraft Logs nimmt die Anmeldung nicht an'; end if;
  end if;
  l := r->'data'->'rateLimitData';
  if (l->>'limitPerHour')::numeric > 0 then
    perform set_config('nexloot.wcl_used', round((l->>'pointsSpentThisHour')::numeric / (l->>'limitPerHour')::numeric, 3)::text, true);
  end if;
  return r->'data';
end $function$;
revoke all on function public.nexloot_speed_ask(p_query text) from public, anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_speed_best(p_guild text)
 RETURNS TABLE(b integer, e integer, code text, f integer, d integer)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select distinct on (y.b) y.b, y.e, y.code, y.i, y.d::integer
    from (select x.e - case when x.e between 250001 and 299999 then 250000 else 0 end as b, x.e, r.code, x.i, x.d, r.hidden, r.start_ms
            from public.nexloot_wcl_reports r
            join public.nexloot_wcl_state st on st.guild = r.guild and st.src = public.nexloot_wcl_src(public.nexloot_wcl_cfg(p_guild)),
                 jsonb_to_recordset(case when jsonb_typeof(r.fights) = 'array' then r.fights else '[]'::jsonb end) as x(e integer, i integer, d numeric, k boolean, z integer, m integer)
           where r.guild = p_guild and r.code ~ '^[A-Za-z0-9]{6,40}$' and x.k and x.e > 0 and x.i > 0 and x.d between 10000 and 14400000
             and (coalesce(nullif(x.m, 0), x.z, 0) = 0 or coalesce(nullif(x.m, 0), x.z, 0) >= 8)) y
   order by y.b, y.d, y.hidden, y.start_ms
$function$;
revoke all on function public.nexloot_speed_best(p_guild text) from public, anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_speed_bosses(p_guild text, p_keys text[])
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  c jsonb := public.nexloot_wcl_cfg(p_guild);
  reg text := regexp_replace(upper(c->>'region'), '[^A-Z]', '', 'g');
  srv text := regexp_replace(lower(c->>'server'), '[^a-z0-9-]', '', 'g');
  lim constant text := 'rateLimitData { limitPerHour pointsSpentThisHour } ';
  ra jsonb := '{}'::jsonb;  -- je Boss die Werte seines Kills
  tk jsonb := '[]'::jsonb;  -- was zu suchen ist: { k: Boss, l: Liste (w, r, s), e, a: für die Abfrage, g: Gilde, d: Dauer, p: Seite, lo, hi: zwischen diesen Seiten, m: vergeblich, ok, i: Platz, x }
  o record;
  j jsonb; y jsonb; x jsonb; g jsonb; q text;
  n integer; p integer; pos integer; best integer; ow integer; d numeric; good boolean;
  t0 timestamptz := clock_timestamp();
begin
  select string_agg(format('b%s: report(code: "%s") { a: rankings(compare: Rankings, timeframe: Today, fightIDs: [%s]) }', s.b, s.code, s.f), ' ')
    into q from public.nexloot_speed_best(p_guild) s where 'b:' || s.b = any (p_keys);
  if q is null then return; end if;
  j := public.nexloot_speed_ask('query { ' || lim || 'reportData { ' || q || ' } }')->'reportData';
  for o in select s.*, t.v as old from public.nexloot_speed_best(p_guild) s join public.nexloot_wcl_speed t on t.guild = p_guild and t.k = 'b:' || s.b where t.k = any (p_keys) loop
    y := j->('b' || o.b)->'a'->'data'->0;
    best := nullif(regexp_replace(coalesce(y->'speed'->>'best', y->'speed'->>'rank', ''), '[^0-9]', '', 'g'), '')::integer;
    if coalesce(best, 0) < 1 or y->'guild'->>'id' is null then continue; end if; -- (diesen Kill kennt die Rangliste noch nicht)
    ra := ra || jsonb_build_object('b:' || o.b, jsonb_build_object('w', best, 'n', (y->'speed'->>'totalParses')::integer,
            'd', (y->>'duration')::numeric::integer, 'z', (y->>'zone')::integer, 'g', (y->'guild'->>'id')::bigint));
    ow := nullif((o.old->>'w')::integer, 0);
    select tk || jsonb_agg(jsonb_build_object('k', 'b:' || o.b, 'l', a.l, 'e', o.e, 'g', y->'guild'->'id', 'd', y->'duration', 'p', least(20, greatest(1, ceil(a.est / 50)::integer)), 'lo', 1, 'hi', 20, 'm', 0, 'ok', false,
             'a', concat(', difficulty: ' || (y->>'difficulty')::integer, ', partition: ' || (y->>'partition')::integer,
                         case when a.l <> 'w' then format(', serverRegion: "%s"', reg) end, case when a.l = 's' then format(', serverSlug: "%s"', srv) end)) order by a.nr)
      into tk from (values (1, 'w', best::numeric), (2, 'r', coalesce(best * (o.old->>'r')::numeric / ow, best * 0.52)), (3, 's', coalesce(best * (o.old->>'s')::numeric / ow, best * 0.12))) a(nr, l, est)
     where a.l <> 'w' or best <= 1000;
  end loop;
  for runde in 1 .. 12 loop
    -- erst weltweit: von dort die genaue Dauer (es kann derselbe Kill aus einem anderen Log zählen), dann Region und Server
    select string_agg(format('t%s: encounter(id: %s) { x: fightRankings(metric: speed, page: %s%s) }', e.nr, e.v->>'e', e.v->>'p', e.v->>'a'), ' ' order by e.nr)
      into q from jsonb_array_elements(tk) with ordinality e(v, nr)
     where not (e.v->>'ok')::boolean and (e.v->>'l' = 'w' or not exists (select 1 from jsonb_array_elements(tk) f(v) where f.v->>'k' = e.v->>'k' and f.v->>'l' = 'w' and not (f.v->>'ok')::boolean));
    exit when q is null or clock_timestamp() > t0 + interval '20 seconds'; -- (antwortet Warcraft Logs so langsam: der Rest beim nächsten Mal)
    j := public.nexloot_speed_ask('query { ' || lim || 'worldData { ' || q || ' } }')->'worldData';
    for i in 0 .. jsonb_array_length(tk) - 1 loop
      y := tk->i;
      if not j ? ('t' || (i + 1)) or (y->>'ok')::boolean then continue; end if;
      x := j->('t' || (i + 1))->'x'->'rankings';
      n := case when jsonb_typeof(x) = 'array' then jsonb_array_length(x) end; -- (null: diese Liste gibt es nicht)
      p := (y->>'p')::integer; pos := null;
      if n > 0 then
        select e.nr, e.v into pos, g from jsonb_array_elements(x) with ordinality e(v, nr) where (e.v->'guild'->>'id')::bigint = (y->>'g')::bigint order by e.nr limit 1;
      end if;
      if pos is not null then
        g := jsonb_build_object('d', (g->>'duration')::numeric::integer, 't', ((g->>'startTime')::numeric / 1000)::bigint);
        y := y || jsonb_build_object('ok', true, 'i', (p - 1) * 50 + pos, 'x', g);
        if (g->>'d')::numeric <> (y->>'d')::numeric then -- die genaue Dauer hilft bei den anderen Listen dieses Bosses
          select jsonb_agg(case when e.v->>'k' = y->>'k' then e.v || jsonb_build_object('d', g->'d', 'lo', 1, 'hi', 20, 'm', 0) else e.v end order by e.nr) into tk from jsonb_array_elements(tk) with ordinality e(v, nr);
        end if;
      else
        d := (y->>'d')::numeric;
        if n is null then y := y || jsonb_build_object('hi', 0);
        elsif n = 0 or d <= (x->0->>'duration')::numeric then y := y || jsonb_build_object('hi', p - 1);
        elsif d >= (x->(n - 1)->>'duration')::numeric and (y->>'m')::integer = 0 then y := y || jsonb_build_object('lo', p + 1);
        else -- hier müssten wir stehen: es zählt wohl ein etwas schnellerer Kill, noch bis zu drei Seiten davor nachsehen
          y := y || jsonb_build_object('hi', p - 1, 'lo', case when (y->>'m')::integer < 3 then greatest(1, p - 1) else p end, 'm', (y->>'m')::integer + 1);
        end if;
        if (y->>'lo')::integer > (y->>'hi')::integer then y := y || jsonb_build_object('ok', true);
        else y := y || jsonb_build_object('p', case when runde > 4 or (y->>'m')::integer > 0 then ((y->>'lo')::integer + (y->>'hi')::integer) / 2 when (y->>'lo')::integer > p then p + 1 else p - 1 end);
        end if;
      end if;
      tk := jsonb_set(tk, array[i::text], y);
    end loop;
  end loop;
  -- merken. Steht unser neuer Kill noch nicht in den Listen, gilt der alte Platz weiter und wir fragen bald wieder
  for o in select t.* from public.nexloot_wcl_speed t where t.guild = p_guild and t.k = any (p_keys) loop
    good := false;
    if ra ? o.k then
      select (ra->o.k) || jsonb_object_agg(e.v->>'l', e.v->'i') filter (where e.v ? 'i') || (array_agg(e.v->'x' order by e.nr) filter (where e.v ? 'x'))[1], bool_and(e.v ? 'i')
        into x, good from jsonb_array_elements(tk) with ordinality e(v, nr) where e.v->>'k' = o.k;
      if x is null and not o.v ? 'w' then x := ra->o.k; end if; -- (in keiner Liste gefunden: wenigstens der Platz weltweit)
      if x is not null then
        good := good and (x->>'d')::integer <= o.bd + 1500;
        if (x->>'d')::integer is distinct from (o.v->>'d')::integer then update public.nexloot_wcl_speed set next_at = now() where guild = p_guild and k = 'z:' || (x->>'z'); end if;
        update public.nexloot_wcl_speed set v = x, at = now() where guild = p_guild and k = o.k;
      end if;
    end if;
    update public.nexloot_wcl_speed set tries = case when good then 0 else tries + 1 end,
           next_at = now() + case when good then interval '12 hours' else least(interval '12 hours', interval '20 minutes' * power(2, least(tries, 6))) end
     where guild = p_guild and k = o.k;
  end loop;
end $function$;
revoke all on function public.nexloot_speed_bosses(p_guild text, p_keys text[]) from public, anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_speed_raids(p_guild text, p_keys text[])
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  fl constant text := '{ worldRank { number } regionRank { number } serverRank { number } }';
  gid bigint; q text; j jsonb; k_ text; x jsonb;
begin
  select (t.v->>'g')::bigint into gid from public.nexloot_wcl_speed t where t.guild = p_guild and t.v ? 'g' group by 1 order by count(*) desc limit 1;
  select string_agg(format('z%s: zoneRanking(zoneId: %s) { speed %s completeRaidSpeed %s }', substring(u from '\d+$'), substring(u from '\d+$'), fl, fl), ' ') into q from unnest(p_keys) u where u ~ '^z:\d{1,9}$';
  if gid is null or q is null then return; end if;
  j := public.nexloot_speed_ask(format('query { rateLimitData { limitPerHour pointsSpentThisHour } guildData { guild(id: %s) { %s } } }', gid, q))->'guildData'->'guild';
  foreach k_ in array p_keys loop
    x := j->replace(k_, ':', '');
    x := jsonb_strip_nulls(jsonb_build_object('w', x->'speed'->'worldRank'->'number', 'r', x->'speed'->'regionRank'->'number', 's', x->'speed'->'serverRank'->'number',
           'cw', x->'completeRaidSpeed'->'worldRank'->'number', 'cr', x->'completeRaidSpeed'->'regionRank'->'number', 'cs', x->'completeRaidSpeed'->'serverRank'->'number'));
    update public.nexloot_wcl_speed set v = case when x = '{}'::jsonb then v else x end, at = case when x = '{}'::jsonb then at else now() end,
           tries = case when x = '{}'::jsonb then tries + 1 else 0 end, next_at = now() + case when x = '{}'::jsonb then interval '2 hours' else interval '12 hours' end
     where guild = p_guild and k = k_;
  end loop;
end $function$;
revoke all on function public.nexloot_speed_raids(p_guild text, p_keys text[]) from public, anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_speed_step()
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  t0 timestamptz := clock_timestamp();
  g text; ks text[]; what text; nb integer := 0; nz integer := 0; er text;
begin
  if public.nexloot_wcl_secret('wcl_client_id') is null or public.nexloot_wcl_secret('wcl_client_secret') is null then return 'Warcraft Logs ist nicht eingerichtet'; end if;
  if not pg_try_advisory_xact_lock(hashtext('nexloot_speed')) then return 'läuft schon'; end if;
  begin -- (das Protokoll dieses Zeitplans nicht voll laufen lassen)
    if extract(minute from now()) < 10 then
      execute 'delete from cron.job_run_details where end_time < now() - interval ''2 days'' and jobid in (select jobid from cron.job where jobname = ''nexloot-speed'')';
    end if;
  exception when others then null;
  end;
  perform set_config('nexloot.wcl_used', '0', true);
  for g in select st.guild from public.nexloot_wcl_state st where st.src = public.nexloot_wcl_src(public.nexloot_wcl_cfg(st.guild)) order by 1 loop
    insert into public.nexloot_wcl_speed as t (guild, k, bd) select g, 'b:' || s.b, s.d from public.nexloot_speed_best(g) s
      on conflict (guild, k) do update set bd = excluded.bd, next_at = now(), tries = 0 where t.bd is distinct from excluded.bd;
    delete from public.nexloot_wcl_speed t where t.guild = g and t.k like 'b:%' and not exists (select 1 from public.nexloot_speed_best(g) s where 'b:' || s.b = t.k);
    if exists (select 1 from public.nexloot_wcl_speed t where t.guild = g and t.k = '!' and t.next_at > now()) then continue; end if;
    for i in 1 .. 4 loop
      exit when clock_timestamp() > t0 + interval '20 seconds' or current_setting('nexloot.wcl_used', true)::numeric > 0.7;
      what := 'b';
      select array_agg(y.k) into ks from (select t.k from public.nexloot_wcl_speed t where t.guild = g and t.k like 'b:%' and t.next_at <= now() order by t.next_at, t.k limit 4) y;
      if ks is null or i = 4 then
        what := 'z';
        insert into public.nexloot_wcl_speed (guild, k) select distinct g, 'z:' || (t.v->>'z') from public.nexloot_wcl_speed t where t.guild = g and t.k like 'b:%' and t.v ? 'z' on conflict do nothing;
        delete from public.nexloot_wcl_speed t where t.guild = g and t.k like 'z:%' and not exists (select 1 from public.nexloot_wcl_speed s where s.guild = g and s.k like 'b:%' and 'z:' || (s.v->>'z') = t.k);
        select array_agg(t.k order by t.k) into ks from public.nexloot_wcl_speed t where t.guild = g and t.k like 'z:%' and t.next_at <= now();
        exit when ks is null;
      end if;
      begin
        if what = 'b' then perform public.nexloot_speed_bosses(g, ks); nb := nb + cardinality(ks); else perform public.nexloot_speed_raids(g, ks); nz := nz + cardinality(ks); end if;
        delete from public.nexloot_wcl_speed where guild = g and k = '!';
      exception when others then
        -- Warcraft Logs antwortet nicht: Pause, erst 10 Minuten, dann länger. Lässt es Anfragen aus dem Rechenzentrum nicht durch: 6 Stunden
        er := left(sqlerrm, 300);
        insert into public.nexloot_wcl_speed as t (guild, k, v, at, next_at, tries)
          values (g, '!', jsonb_build_object('err', er), now(), now() + case when er ~ 'Fehler 404|human-challenge' then interval '6 hours' else interval '10 minutes' end, 1)
          on conflict (guild, k) do update set v = excluded.v, at = now(), tries = t.tries + 1,
             next_at = now() + case when er ~ 'Fehler 404|human-challenge' then interval '6 hours' else least(interval '6 hours', interval '10 minutes' * power(2, least(t.tries, 6))) end;
        update public.nexloot_wcl_speed set tries = tries + 1, next_at = greatest(next_at, now() + interval '15 minutes') where guild = g and k = any (ks); -- (beim nächsten Mal sind andere zuerst dran)
      end;
      exit when what = 'z' or er is not null;
    end loop;
  end loop;
  return nb || ' Bosse, ' || nz || ' Raids' || coalesce(' - ' || er, '');
end $function$;
revoke all on function public.nexloot_speed_step() from public, anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_state_app(p_guild text, p_secret text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare r jsonb;
begin
  perform public.nexloot_check(p_guild, p_secret);
  select jsonb_build_object('rev', rev, 'data', data, 'updated_at', updated_at, 'updated_by', updated_by) into r
    from public.nexloot_state where guild = p_guild;
  return r;
end $function$;
revoke all on function public.nexloot_state_app(p_guild text, p_secret text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_state_app(p_guild text, p_secret text) to anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_touch(p_guild text)
 RETURNS nexloot_users
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  me record;
  u public.nexloot_users;
begin
  if p_guild is null or p_guild = '' then raise exception 'NexLoot: Gilde fehlt'; end if;
  -- nur Gilden, die es hier gibt (mit Schreib-Passwort aus nexloot.sql) - sonst ließen sich beliebig viele anlegen
  if not exists (select 1 from public.nexloot_secret where guild = p_guild) then raise exception 'NexLoot: unbekannte Gilde'; end if;
  select * into me from public.nexloot_my_discord();
  insert into public.nexloot_users (guild, discord_id, uid, name, avatar, seen_at)
    values (p_guild, me.did, auth.uid(), me.dname, me.avatar, now())
    on conflict (guild, discord_id) do update
      set uid = excluded.uid, name = excluded.name, avatar = excluded.avatar, seen_at = now()
    returning * into u;
  return u;
end $function$;
revoke all on function public.nexloot_touch(p_guild text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_touch(p_guild text) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_twinks(p_guild text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin -- nexloot-schutz:mitglieder (nexloot_zugang.sql): Webapp nur für Mitglieder
  perform public.nexloot_view_need($1);
  return public.nexloot_twinks__offen($1);
end $function$;
revoke all on function public.nexloot_twinks(p_guild text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_twinks(p_guild text) to anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_twinks__offen(p_guild text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_agg(g.names order by g.names->>0), '[]'::jsonb)
    from (
      select jsonb_agg(l.char_name order by l.fav desc, l.char_name) as names
        from public.nexloot_links l
        join public.nexloot_members m on m.guild = l.guild and m.name = l.char_name and m.in_guild
       where l.guild = p_guild and l.ok
       group by l.discord_id
      having count(*) > 1
    ) g;
$function$;
revoke all on function public.nexloot_twinks__offen(p_guild text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_twinks__offen(p_guild text) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_unclaim(p_guild text, p_char text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  u public.nexloot_users;
  wasfav boolean;
begin
  u := public.nexloot_touch(p_guild);
  delete from public.nexloot_links where guild = p_guild and char_name = p_char and discord_id = u.discord_id returning fav into wasfav;
  if wasfav then perform public.nexloot_fix_fav(p_guild, u.discord_id); end if; -- anderer Charakter wird Favorit
  return public.nexloot_me_json(p_guild, u);
end $function$;
revoke all on function public.nexloot_unclaim(p_guild text, p_char text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_unclaim(p_guild text, p_char text) to authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_unlock(p_guild text, p_secret text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare u public.nexloot_users;
begin
  perform public.nexloot_check(p_guild, p_secret);
  u := public.nexloot_touch(p_guild);
  update public.nexloot_users set role = 'officer', unlocked_at = now()
    where guild = p_guild and discord_id = u.discord_id returning * into u;
  return public.nexloot_me_json(p_guild, u);
end $function$;
revoke all on function public.nexloot_unlock(p_guild text, p_secret text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_unlock(p_guild text, p_secret text) to authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_ver(v text)
 RETURNS integer[]
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select case when v ~ '^\d{1,5}(\.\d{1,5}){0,3}$' then string_to_array(v, '.')::int[] else '{0}'::int[] end
$function$;
revoke all on function public.nexloot_ver(v text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_ver(v text) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_view_guilds()
 RETURNS text[]
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare g text[];
begin
  select coalesce(array_agg(s.guild), '{}') into g from public.nexloot_secret s where public.nexloot_can_view(s.guild);
  if cardinality(g) = 0 and exists (select 1 from public.nexloot_secret) then
    raise exception 'NexLoot: nur für Mitglieder der Gilde (Webapp: mit Discord anmelden und den Charakter bestätigen; Companion-App: Version 1.15 oder neuer nötig)';
  end if;
  return g;
end $function$;
revoke all on function public.nexloot_view_guilds() from public, anon, authenticated, service_role;
grant execute on function public.nexloot_view_guilds() to anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_view_guilds_pub()
 RETURNS text[]
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare g text[];
begin
  select coalesce(array_agg(s.guild), '{}') into g from public.nexloot_secret s where public.nexloot_can_view_guild(s.guild);
  if cardinality(g) = 0 and exists (select 1 from public.nexloot_secret) then
    raise exception 'NexLoot: nur für Mitglieder der Gilde (Webapp: mit Discord anmelden und den Charakter bestätigen; Companion-App: Version 1.15 oder neuer nötig)';
  end if;
  return g;
end $function$;
revoke all on function public.nexloot_view_guilds_pub() from public, anon, authenticated, service_role;
grant execute on function public.nexloot_view_guilds_pub() to anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_view_need(p_guild text)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.nexloot_can_view(p_guild) then
    raise exception 'NexLoot: nur für Mitglieder der Gilde (Webapp: mit Discord anmelden und den Charakter bestätigen; Companion-App: Version 1.15 oder neuer nötig)';
  end if;
end $function$;
revoke all on function public.nexloot_view_need(p_guild text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_view_need(p_guild text) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_view_need_pub(p_guild text)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.nexloot_can_view_guild(p_guild) then
    raise exception 'NexLoot: nur für Mitglieder der Gilde (Webapp: mit Discord anmelden und den Charakter bestätigen; Companion-App: Version 1.15 oder neuer nötig)';
  end if;
end $function$;
revoke all on function public.nexloot_view_need_pub(p_guild text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_view_need_pub(p_guild text) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_view_ok(p_guild text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  return jsonb_build_object('members_only', public.nexloot_members_only(p_guild), 'can_view', public.nexloot_can_view(p_guild),
                            'public_guild', public.nexloot_public_guild(p_guild), 'login', auth.uid() is not null);
end $function$;
revoke all on function public.nexloot_view_ok(p_guild text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_view_ok(p_guild text) to anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_viewer_did()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select i.provider_id from auth.identities i where i.user_id = auth.uid() and i.provider = 'discord' limit 1
$function$;
revoke all on function public.nexloot_viewer_did() from public, anon, authenticated, service_role;
grant execute on function public.nexloot_viewer_did() to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_votes(p_guild text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  perform public.nexloot_need_officer(p_guild);
  return coalesce((select jsonb_agg(jsonb_build_object('host', host, 'sid', sid, 'items', items) order by sid desc)
                     from public.nexloot_votes where guild = p_guild), '[]'::jsonb);
end $function$;
revoke all on function public.nexloot_votes(p_guild text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_votes(p_guild text) to authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_votes_push(p_guild text, p_votes jsonb, p_secret text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  e jsonb;
  cnt int := 0;
begin
  perform public.nexloot_check(p_guild, p_secret);
  if p_votes is null or jsonb_typeof(p_votes) <> 'array' or jsonb_array_length(p_votes) > 300 then raise exception 'NexLoot: ungültige Daten'; end if;
  for e in select value from jsonb_array_elements(p_votes) loop
    if jsonb_typeof(e) <> 'object' or coalesce(e->>'host', '') = '' or jsonb_typeof(e->'sid') <> 'number'
       or jsonb_typeof(e->'items') <> 'array' or jsonb_array_length(e->'items') > 200 then continue; end if;
    insert into public.nexloot_votes as v (guild, host, sid, items, updated_at)
      values (p_guild, left(e->>'host', 64), floor((e->>'sid')::numeric)::bigint, e->'items', now())
      on conflict (guild, host, sid) do update set items = excluded.items, updated_at = now()
      where v.items is distinct from excluded.items;
    if found then cnt := cnt + 1; end if;
  end loop;
  delete from public.nexloot_votes where guild = p_guild and updated_at < now() - interval '400 days';
  return jsonb_build_object('ok', true, 'n', cnt);
end $function$;
revoke all on function public.nexloot_votes_push(p_guild text, p_votes jsonb, p_secret text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_votes_push(p_guild text, p_votes jsonb, p_secret text) to anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_wcl_add(p_guild text, p_code text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  u public.nexloot_users;
  t text := btrim(coalesce(p_code, ''));
  c text;
  isnew boolean;
begin
  u := public.nexloot_need_officer(p_guild);
  c := substring(t from '/reports/([A-Za-z0-9]{6,40})');
  if c is null and t ~ '^[A-Za-z0-9]{6,40}$' then c := t; end if;
  if c is null then
    raise exception 'NexLoot: Das ist kein Log von Warcraft Logs - bitte den Link (…/reports/…) oder den Code einfügen';
  end if;
  insert into public.nexloot_wcl_reports as r (guild, code, start_ms, need, tries, manual, hidden, edit_by, edit_at, at)
    values (p_guild, c, (extract(epoch from now()) * 1000)::bigint, true, 0, true, false, u.name, now(), now())
  on conflict (guild, code) do update
     set hidden = false, manual = true, edit_by = excluded.edit_by, edit_at = now(),
         need = r.need or r.fights is null, tries = case when r.fights is null then 0 else r.tries end
  returning (xmax = 0) into isnew;
  return jsonb_build_object('ok', true, 'code', c, 'new', isnew);
end $function$;
revoke all on function public.nexloot_wcl_add(p_guild text, p_code text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_wcl_add(p_guild text, p_code text) to authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_wcl_api()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((select t.api from public.nexloot_wcl_token t
                    where t.id = 1 and t.api ~ '^https://([a-z0-9-]+\.)*warcraftlogs\.com/api/v2/client$'),
                  'https://forever.warcraftlogs.com/api/v2/client')
$function$;
revoke all on function public.nexloot_wcl_api() from public, anon, authenticated, service_role;
grant execute on function public.nexloot_wcl_api() to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_wcl_app_on(p_guild text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((select s.app_seen_at > now() - interval '10 minutes' and s.app_ok_at > now() - interval '1 hour'
                     from public.nexloot_wcl_state s where s.guild = p_guild), false)
$function$;
revoke all on function public.nexloot_wcl_app_on(p_guild text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_wcl_app_on(p_guild text) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_wcl_astep(p_guild text, p_secret text, p_app text, p_by text DEFAULT NULL::text, p_kind text DEFAULT NULL::text, p_status integer DEFAULT NULL::integer, p_res jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  perform public.nexloot_check(p_guild, p_secret);
  if coalesce(p_app, '') !~ '^[A-Za-z0-9-]{8,64}$' then raise exception 'NexLoot: ungültige App-Kennung'; end if;
  if public.nexloot_wcl_secret('wcl_client_id') is null or public.nexloot_wcl_secret('wcl_client_secret') is null then
    return jsonb_build_object('kind', 'off');
  end if;
  insert into public.nexloot_wcl_state (guild) values (p_guild) on conflict (guild) do nothing;
  update public.nexloot_wcl_state set app_seen_at = now() where guild = p_guild;
  return public.nexloot_wcl_xstep(p_guild, false, p_kind, p_status, p_res, 'app', p_app, left(nullif(btrim(coalesce(p_by, '')), ''), 64));
end $function$;
revoke all on function public.nexloot_wcl_astep(p_guild text, p_secret text, p_app text, p_by text, p_kind text, p_status integer, p_res jsonb) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_wcl_astep(p_guild text, p_secret text, p_app text, p_by text, p_kind text, p_status integer, p_res jsonb) to anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_wcl_bstep(p_guild text, p_force boolean DEFAULT false, p_kind text DEFAULT NULL::text, p_status integer DEFAULT NULL::integer, p_res jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  perform public.nexloot_need_officer(p_guild);
  if p_kind is null and public.nexloot_wcl_app_on(p_guild) then return jsonb_build_object('kind', 'none'); end if;
  return public.nexloot_wcl_xstep(p_guild, coalesce(p_force, false), p_kind, p_status, p_res, 'browser', null, null);
end $function$;
revoke all on function public.nexloot_wcl_bstep(p_guild text, p_force boolean, p_kind text, p_status integer, p_res jsonb) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_wcl_bstep(p_guild text, p_force boolean, p_kind text, p_status integer, p_res jsonb) to authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_wcl_cfg(p_guild text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with s as (select value as v from public.nexloot_settings where guild = p_guild and key = 'wcl' and jsonb_typeof(value) = 'object')
  select jsonb_build_object(
    'name',   coalesce(nullif(btrim((select v->>'name' from s)), ''), p_guild),
    'server', coalesce(nullif(lower(btrim((select v->>'server' from s))), ''), 'normal'),
    'region', coalesce(nullif(lower(btrim((select v->>'region' from s))), ''), 'eu'),
    'user',   (select case when v->>'user' ~ '^[1-9][0-9]{0,9}$' then (v->>'user')::bigint end from s))
$function$;
revoke all on function public.nexloot_wcl_cfg(p_guild text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_wcl_cfg(p_guild text) to service_role;

-- ---- Funktionen 4/4
set check_function_bodies = off;
set client_min_messages = warning;
CREATE OR REPLACE FUNCTION public.nexloot_wcl_check(p_guild text DEFAULT NULL::text)
 RETURNS TABLE(schritt text, ergebnis text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  g text := coalesce(p_guild, (select s.guild from public.nexloot_secret s order by s.guild limit 1));
  c jsonb;
  a text := public.nexloot_wcl_secret('wcl_client_id');
  b text := public.nexloot_wcl_secret('wcl_client_secret');
  basic text;
  r jsonb;
  j jsonb;
  res jsonb;
  l jsonb;
  st int;
  tok_f text;
  tok_w text;
  tok text;
  host_ text;
  good text;
  pf jsonb;
  pw jsonb;
  pv jsonb;
  s0 int;
begin
  schritt := '1 Vault: wcl_client_id';
  ergebnis := case when a is null then 'fehlt - in Supabase unter Vault anlegen'
                   when a ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then 'vorhanden'
                   else 'vorhanden, aber ungewöhnlich (' || char_length(a) || ' Zeichen) - eine Client ID sieht so aus: 8-4-4-4-12 Zeichen mit Bindestrichen' end;
  return next;
  schritt := '2 Vault: wcl_client_secret';
  ergebnis := case when b is null then 'fehlt - in Supabase unter Vault anlegen' when b ~ '\s' then 'vorhanden, enthält aber Leerzeichen - neu eintragen'
                   else 'vorhanden (' || char_length(b) || ' Zeichen)' end;
  return next;
  -- Seite und Schnittstelle (ohne Anmeldung)
  schritt := '3 forever.warcraftlogs.com erreichbar';
  begin
    r := public.nexloot_wcl_http('https://forever.warcraftlogs.com/', null, null, null, 'GET', 'text/html');
    st := (r->>'status')::int;
    ergebnis := case when st = 200 then 'ja (200)' || case when jsonb_array_length(r->'loc') > 0 then ' · umgeleitet nach ' || left(r->'loc'->>(jsonb_array_length(r->'loc') - 1), 100) else '' end
                     else 'Fehler ' || st || ' (' || public.nexloot_wcl_why(r) || ')' end;
  exception when others then ergebnis := 'Fehler: ' || regexp_replace(sqlerrm, '^NexLoot: ', '');
  end;
  return next;
  schritt := '4 Schnittstelle ohne Anmeldung';
  begin
    r := public.nexloot_wcl_http('https://forever.warcraftlogs.com/api/v2/client', null, 'application/json', '{"query":"{ rateLimitData { limitPerHour } }"}');
    st := (r->>'status')::int;
    ergebnis := case when st = 401 then 'ok, die Schnittstelle ist da (401: ' || public.nexloot_wcl_why(r) || ')'
                     else 'Fehler ' || st || ' (' || public.nexloot_wcl_why(r) || ')' end;
  exception when others then ergebnis := 'Fehler: ' || regexp_replace(sqlerrm, '^NexLoot: ', '');
  end;
  return next;
  if a is null or b is null then return; end if;
  basic := 'Basic ' || replace(replace(encode(convert_to(a || ':' || b, 'UTF8'), 'base64'), E'\n', ''), E'\r', '');
  -- Anmeldung auf beiden Adressen (das Token selbst wird nie gezeigt)
  for i in 1..2 loop
    host_ := case i when 1 then 'https://forever.warcraftlogs.com' else 'https://www.warcraftlogs.com' end;
    schritt := (4 + i) || ' Anmeldung ' || replace(host_, 'https://', '');
    begin
      r := public.nexloot_wcl_http(host_ || '/oauth/token', basic, 'application/x-www-form-urlencoded', 'grant_type=client_credentials');
      st := (r->>'status')::int;
      begin j := (r->>'body')::jsonb; exception when others then j := null; end;
      if st = 200 and jsonb_typeof(j) = 'object' and coalesce(j->>'access_token', '') <> '' then
        if i = 1 then tok_f := j->>'access_token'; else tok_w := j->>'access_token'; end if;
        ergebnis := 'ok';
      else
        ergebnis := 'Fehler ' || st || ' (' || public.nexloot_wcl_why(r) || ')';
      end if;
    exception when others then ergebnis := 'Fehler: ' || regexp_replace(sqlerrm, '^NexLoot: ', '');
    end;
    return next;
  end loop;
  -- Abfrage mit Anmeldung (0.54.3: mit den Raids, die die Seite kennt)
  tok := coalesce(tok_f, tok_w);
  schritt := '7 Abfrage forever.warcraftlogs.com' || case when tok_f is null and tok_w is not null then ' (Token von www)' else '' end;
  if tok is null then ergebnis := 'übersprungen (keine Anmeldung)'; return next; return; end if;
  begin
    pf := public.nexloot_wcl_probe('https://forever.warcraftlogs.com/api/v2/client', tok);
    if (pf->>'status')::int <> 200 and tok_f is not null and tok_w is not null then
      ergebnis := public.nexloot_wcl_probe_text(pf, true);
      return next;
      schritt := '7b Abfrage forever.warcraftlogs.com mit dem Token von www';
      pf := public.nexloot_wcl_probe('https://forever.warcraftlogs.com/api/v2/client', tok_w);
      if (pf->>'status')::int = 200 then tok := tok_w; end if;
    end if;
    ergebnis := public.nexloot_wcl_probe_text(pf, true);
    if (pf->>'status')::int = 200 then good := 'https://forever.warcraftlogs.com/api/v2/client'; end if;
  exception when others then ergebnis := 'Fehler: ' || regexp_replace(sqlerrm, '^NexLoot: ', '');
  end;
  return next;
  -- antwortet forever nicht: zum Vergleich www (ohne und mit Anmeldung) und vanilla
  if good is null then
    schritt := 'Vergleich: www.warcraftlogs.com ohne Anmeldung';
    begin
      r := public.nexloot_wcl_http('https://www.warcraftlogs.com/api/v2/client', null, 'application/json', '{"query":"{ rateLimitData { limitPerHour } }"}');
      s0 := (r->>'status')::int;
      ergebnis := case when s0 = 401 then '401 (' || public.nexloot_wcl_why(r) || ')' else 'Fehler ' || s0 || ' (' || public.nexloot_wcl_why(r) || ')' end;
    exception when others then ergebnis := 'Fehler: ' || regexp_replace(sqlerrm, '^NexLoot: ', '');
    end;
    return next;
    schritt := 'Vergleich: Abfrage www.warcraftlogs.com' || case when tok_w is null then ' (Token von forever)' else '' end;
    begin
      pw := public.nexloot_wcl_probe('https://www.warcraftlogs.com/api/v2/client', coalesce(tok_w, tok_f));
      ergebnis := public.nexloot_wcl_probe_text(pw, false);
      if (pw->>'status')::int = 200 and (pw->>'forever')::boolean then
        good := 'https://www.warcraftlogs.com/api/v2/client';
        tok := coalesce(tok_w, tok_f);
      end if;
    exception when others then ergebnis := 'Fehler: ' || regexp_replace(sqlerrm, '^NexLoot: ', '');
    end;
    return next;
    schritt := 'Vergleich: Abfrage vanilla.warcraftlogs.com';
    begin
      pv := public.nexloot_wcl_probe('https://vanilla.warcraftlogs.com/api/v2/client', coalesce(tok_w, tok_f));
      ergebnis := public.nexloot_wcl_probe_text(pv, false);
    exception when others then ergebnis := 'Fehler: ' || regexp_replace(sqlerrm, '^NexLoot: ', '');
    end;
    return next;
  end if;
  schritt := '8 Ergebnis';
  ergebnis := case
    when good like 'https://forever.%' then 'NexLoot fragt forever.warcraftlogs.com ab'
    when good is not null then 'NexLoot fragt ab jetzt www.warcraftlogs.com ab (dort sind die Forever-Raids)'
    when (pw->>'status')::int = 200 or (pv->>'status')::int = 200 then
      'Client und Anmeldung sind in Ordnung (andere Warcraft-Logs-Seiten antworten), nur die Forever-Schnittstelle lässt Supabase nicht durch - das liegt bei Warcraft Logs; die Logs holt dann die Companion-App (ab 1.17.0)'
    when (pf->>'status')::int = 404 and (pw->>'status')::int = 404 and (pv->>'status')::int = 404 then
      'Warcraft Logs nimmt das Token auf keiner Seite an (überall 404) - vermutlich ist der Client noch nicht freigeschaltet'
    else 'keine Schnittstelle antwortet richtig - siehe die Zeilen darüber' end;
  return next;
  -- (0.54.4) holt eine Companion-App die Logs?
  schritt := '8b Companion-App';
  ergebnis := (select case
      when s.app_ok_at is not null then 'holt die Logs' || coalesce(' (App von ' || s.app_by || ')', '') || ' - zuletzt '
           || to_char(s.app_ok_at at time zone 'Europe/Berlin', 'DD.MM.YYYY HH24:MI')
           || case when public.nexloot_wcl_app_on(s.guild) then '' else ' - gerade nicht aktiv' end
      when s.app_seen_at is not null then 'meldet sich' || coalesce(' (App von ' || s.app_by || ')', '') || ', hat aber noch keine Logs geholt'
           || coalesce(' - zuletzt: ' || regexp_replace(s.err, '^NexLoot: ', ''), '')
      end from public.nexloot_wcl_state s where s.guild = g);
  ergebnis := coalesce(ergebnis, 'noch keine - ab Companion-App 1.17.0 holt eine laufende App die Logs');
  return next;
  -- das funktionierende Token und die Adresse für die Webapp behalten, sonst neu anmelden lassen
  delete from public.nexloot_wcl_token;
  if good is null then return; end if;
  insert into public.nexloot_wcl_token (id, cid, token, until, host, at, api)
    values (1, encode(digest(convert_to(a || ':' || b, 'UTF8'), 'sha256'), 'hex'), tok, now() + interval '300 days',
            case when tok = tok_f then 'https://forever.warcraftlogs.com' else 'https://www.warcraftlogs.com' end, now(), good);
  update public.nexloot_wcl_state set blocked_until = null, err = null, err_at = null where blocked_until is not null;
  if g is null then schritt := '9 Gilde'; ergebnis := 'keine Gilde in NexLoot gefunden'; return next; return; end if;
  c := public.nexloot_wcl_cfg(g);
  if c->>'user' is not null then
    schritt := '9 Benutzer ' || (c->>'user');
    ergebnis := 'eingestellt: persönliche Logs statt der Gilde';
    return next;
  else
    schritt := '9 Gilde „' || (c->>'name') || '“ (' || upper(c->>'region') || ' · ' || (c->>'server') || ')';
    begin
      res := public.nexloot_wcl_gql('query($name: String, $server: String, $region: String) { guildData { guild(name: $name, serverSlug: $server, serverRegion: $region) { id name } } }',
               jsonb_build_object('name', c->>'name', 'server', c->>'server', 'region', c->>'region'));
      ergebnis := case when res ? 'relogin' then 'Fehler: Warcraft Logs nimmt die Anmeldung nicht an'
                       when jsonb_typeof(res->'data'->'guildData'->'guild') = 'object' then 'gefunden (Nummer ' || (res->'data'->'guildData'->'guild'->>'id') || ')'
                       else 'nicht gefunden - in der Webapp unter Logs -> Einstellungen Name, Region und Server prüfen' ||
                            coalesce(' (' || left(res->'errors'->0->>'message', 120) || ')', '') end;
    exception when others then ergebnis := 'Fehler: ' || regexp_replace(sqlerrm, '^NexLoot: ', '');
    end;
    return next;
  end if;
  schritt := '10 Öffentliche Logs';
  begin
    if c->>'user' is not null then
      res := public.nexloot_wcl_gql('query($user: Int) { reportData { reports(userID: $user, limit: 3) { total data { title startTime zone { name } } } } rateLimitData { limitPerHour pointsSpentThisHour } }',
               jsonb_build_object('user', (c->>'user')::bigint));
    else
      res := public.nexloot_wcl_gql('query($name: String, $server: String, $region: String) { reportData { reports(guildName: $name, guildServerSlug: $server, guildServerRegion: $region, limit: 3) { total data { title startTime zone { name } } } } rateLimitData { limitPerHour pointsSpentThisHour } }',
               jsonb_build_object('name', c->>'name', 'server', c->>'server', 'region', c->>'region'));
    end if;
    l := res->'data'->'reportData'->'reports'->'data';
    if jsonb_typeof(l) is distinct from 'array' then
      ergebnis := 'keine Liste (' || left(coalesce(res->'errors'->0->>'message', 'unerwartete Antwort'), 150) || ')';
    else
      ergebnis := coalesce(res->'data'->'reportData'->'reports'->>'total', jsonb_array_length(l)::text) || ' Logs' ||
        coalesce(', neuestes: ' || (select to_char(to_timestamp(((l->0->>'startTime')::numeric / 1000)::double precision) at time zone 'Europe/Berlin', 'DD.MM.YYYY HH24:MI')
                                    || ' ' || coalesce(l->0->'zone'->>'name', l->0->>'title', '')), '');
    end if;
  exception when others then ergebnis := 'Fehler: ' || regexp_replace(sqlerrm, '^NexLoot: ', '');
  end;
  return next;
end $function$;
revoke all on function public.nexloot_wcl_check(p_guild text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_wcl_check(p_guild text) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_wcl_fetch_details(p_guild text)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  codes text[] := public.nexloot_wcl_need_codes(p_guild, 4);
  q jsonb;
  res jsonb;
begin
  if codes is null then return 'ok'; end if;
  q := public.nexloot_wcl_q_details(codes);
  res := public.nexloot_wcl_gql(q->>'query', q->'variables');
  if res ? 'relogin' then return 'relogin'; end if;
  perform public.nexloot_wcl_store_details(p_guild, codes, res);
  return 'ok';
end $function$;
revoke all on function public.nexloot_wcl_fetch_details(p_guild text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_wcl_fetch_details(p_guild text) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_wcl_fetch_list(p_guild text, c jsonb, p_all boolean)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  p jsonb := public.nexloot_wcl_q_list(c, p_all);
  res jsonb;
begin
  res := public.nexloot_wcl_gql(p->>'query', p->'variables');
  if res ? 'relogin' then return 'relogin'; end if;
  perform public.nexloot_wcl_store_list(p_guild, c, res, p);
  return 'ok';
end $function$;
revoke all on function public.nexloot_wcl_fetch_list(p_guild text, c jsonb, p_all boolean) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_wcl_fetch_list(p_guild text, c jsonb, p_all boolean) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_wcl_gql(p_query text, p_vars jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  tok text := public.nexloot_wcl_token(false);
  r jsonb;
  j jsonb;
  st int;
begin
  if tok is null then return jsonb_build_object('relogin', true); end if;
  r := public.nexloot_wcl_http(public.nexloot_wcl_api(), 'Bearer ' || tok, 'application/json',
         jsonb_build_object('query', p_query, 'variables', coalesce(p_vars, '{}'::jsonb))::text);
  st := (r->>'status')::int;
  begin j := (r->>'body')::jsonb; exception when others then j := null; end;
  if st = 401 then
    if coalesce(r->>'body', '') ~* 'opted into' then
      raise exception 'NexLoot: Warcraft Logs: der Client ist noch nicht für die neuen Grenzen freigeschaltet - bei forever.warcraftlogs.com im Profil unter „Web API“ „Use New Limits“ klicken';
    end if;
    if exists (select 1 from public.nexloot_wcl_token where id = 1 and at > now() - interval '2 minutes') then
      raise exception 'NexLoot: Warcraft Logs nimmt die Anmeldung nicht an (%)', public.nexloot_wcl_why(r);   -- (gerade erst angemeldet: nicht im Kreis)
    end if;
    return jsonb_build_object('relogin', true);
  end if;
  if st = 429 then
    raise exception 'NexLoot: Warcraft Logs: für diese Stunde sind die Abfragen aufgebraucht - später noch einmal versuchen';
  end if;
  if st <> 200 or jsonb_typeof(j) is distinct from 'object' then
    raise exception 'NexLoot: Warcraft Logs antwortet mit Fehler % (%)', st, public.nexloot_wcl_why(r);
  end if;
  if jsonb_typeof(j->'data') is distinct from 'object' then
    raise exception 'NexLoot: Warcraft Logs: %', left(coalesce(j->'errors'->0->>'message', 'unerwartete Antwort'), 200);
  end if;
  return j;
end $function$;
revoke all on function public.nexloot_wcl_gql(p_query text, p_vars jsonb) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_wcl_gql(p_query text, p_vars jsonb) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_wcl_hide(p_guild text, p_code text, p_hide boolean DEFAULT true)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  u public.nexloot_users;
  n int;
begin
  u := public.nexloot_need_officer(p_guild);
  update public.nexloot_wcl_reports
     set hidden = coalesce(p_hide, true), edit_by = u.name, edit_at = now()
   where guild = p_guild and code = btrim(coalesce(p_code, ''));
  get diagnostics n = row_count;
  if n = 0 then raise exception 'NexLoot: Diesen Log gibt es nicht (mehr) - bitte neu laden'; end if;
  return jsonb_build_object('ok', true, 'code', btrim(p_code), 'hidden', coalesce(p_hide, true));
end $function$;
revoke all on function public.nexloot_wcl_hide(p_guild text, p_code text, p_hide boolean) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_wcl_hide(p_guild text, p_code text, p_hide boolean) to authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_wcl_http(p_url text, p_auth text, p_ctype text, p_body text, p_method text DEFAULT 'POST'::text, p_accept text DEFAULT 'application/json'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  r http_response;
  m text := upper(coalesce(p_method, 'POST'));
  hs http_header[] := array[http_header('Accept', coalesce(p_accept, 'application/json')),
                            http_header('User-Agent', 'NexLoot/0.54 (WoW Forever guild tool; Supabase)')];
  nxt text;
  moved text;
begin
  if p_auth is not null then hs := hs || http_header('Authorization', p_auth); end if;
  if p_body is not null then hs := hs || http_header('Expect', ''); end if;
  begin perform http_set_curlopt('CURLOPT_TIMEOUT_MS', '6000'); exception when others then null; end;
  begin
    r := http((m, p_url, hs, p_ctype, p_body)::http_request);
  exception when others then
    raise exception 'NexLoot: Warcraft Logs ist gerade nicht erreichbar (%)', left(sqlerrm, 160);
  end;
  -- umgeleitet und ohne Erfolg (curl macht dabei aus POST ein GET): noch einmal direkt an die neue Adresse schicken -
  -- aber nur zu Warcraft Logs (https, …warcraftlogs.com)
  if m = 'POST' and r.status not between 200 and 299 then
    select x.value into nxt from unnest(r.headers) with ordinality as x(field, value, n) where lower(x.field) = 'location' order by x.n desc limit 1;
    if nxt ~ '^/' then nxt := substring(p_url from '^https://[^/]+') || nxt; end if;
    if nxt ~* '^https://([a-z0-9-]+\.)*warcraftlogs\.com(/|$)' and nxt <> p_url then
      begin
        r := http((m, nxt, hs, p_ctype, p_body)::http_request);
        moved := nxt;
      exception when others then null;   -- (dann gilt die erste Antwort)
      end;
    end if;
  end if;
  return jsonb_build_object('status', r.status, 'body', r.content, 'ctype', r.content_type, 'moved', moved,
    'loc', coalesce((select jsonb_agg(x.value) from unnest(r.headers) x where lower(x.field) = 'location'), '[]'::jsonb),
    'server', (select x.value from unnest(r.headers) x where lower(x.field) = 'server' limit 1),
    'cf', exists (select 1 from unnest(r.headers) x where lower(x.field) = 'cf-ray'));
end $function$;
revoke all on function public.nexloot_wcl_http(p_url text, p_auth text, p_ctype text, p_body text, p_method text, p_accept text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_wcl_http(p_url text, p_auth text, p_ctype text, p_body text, p_method text, p_accept text) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_wcl_logs(p_guild text, p_before bigint DEFAULT NULL::bigint, p_limit integer DEFAULT 20)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  c jsonb;
  st public.nexloot_wcl_state;
  lim int := greatest(1, least(coalesce(p_limit, 20), 50));
  off boolean;
  l jsonb;
  n int;
  hl jsonb;
begin
  perform public.nexloot_view_need(p_guild);
  c := public.nexloot_wcl_cfg(p_guild);
  select * into st from public.nexloot_wcl_state where guild = p_guild;
  off := coalesce(public.nexloot_is_officer(p_guild, public.nexloot_viewer_did()), false);
  if st.src is distinct from public.nexloot_wcl_src(c) then st.list_at := null; st.err := null; st.err_at := null; end if;
  select coalesce(jsonb_agg(jsonb_build_object('code', t.code, 'title', t.title, 'start', t.start_ms, 'end', t.end_ms, 'zone', t.zone,
           'zone_id', t.zone_id, 'owner', t.owner, 'fights', t.fights, 'players', t.players, 'full', t.full_run, 'need', t.need,
           'manual', t.manual)
           order by t.start_ms desc), '[]'::jsonb), count(*)
    into l, n
    from (select * from public.nexloot_wcl_reports
           where guild = p_guild and not hidden and (p_before is null or start_ms < p_before) and st.src = public.nexloot_wcl_src(c)
           order by start_ms desc limit lim + 1) t;
  -- (0.58.1) ausgeblendete Logs: nur Offiziere sehen sie (zum Zurückholen)
  if off then
    select coalesce(jsonb_agg(jsonb_build_object('code', h.code, 'title', h.title, 'start', h.start_ms, 'zone', h.zone, 'owner', h.owner,
             'by', h.edit_by, 'at', case when h.edit_at is not null then (extract(epoch from h.edit_at))::bigint end) order by h.start_ms desc), '[]'::jsonb)
      into hl
      from (select * from public.nexloot_wcl_reports where guild = p_guild and hidden and st.src = public.nexloot_wcl_src(c)
             order by start_ms desc limit 50) h;
  end if;
  if n > lim then l := l - lim; end if;
  return jsonb_build_object(
    'ready', public.nexloot_wcl_secret('wcl_client_id') is not null and public.nexloot_wcl_secret('wcl_client_secret') is not null,
    'officer', off,
    'src', c,
    'list_at', case when st.list_at is not null then (extract(epoch from st.list_at))::bigint end,
    'stale', st.list_at is null or st.list_at < now() - interval '15 minutes',
    'pending', (select count(*) from public.nexloot_wcl_reports where guild = p_guild and need and st.src = public.nexloot_wcl_src(c)),
    'err', st.err,
    'err_at', case when st.err_at is not null then (extract(epoch from st.err_at))::bigint end,
    'blocked', coalesce(st.blocked_until > now(), false) and not public.nexloot_wcl_app_on(p_guild),
    'app', case when public.nexloot_wcl_app_on(p_guild) then jsonb_build_object('by', st.app_by, 'at', (extract(epoch from st.app_ok_at))::bigint) end,
    'points', case when off then st.points end,
    'reports', l,
    'hidden', hl,
    'more', n > lim);
end $function$;
revoke all on function public.nexloot_wcl_logs(p_guild text, p_before bigint, p_limit integer) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_wcl_logs(p_guild text, p_before bigint, p_limit integer) to anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_wcl_need_chars(p_guild text, n integer)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with c as (select public.nexloot_wcl_cfg(p_guild) as c),
  seen as (
    select distinct on (lower(btrim(x->>'n'))) lower(btrim(x->>'n')) as key, public.nexloot_wcl_slug(x->>'s') as server
      from public.nexloot_wcl_reports r,
           jsonb_array_elements(case when jsonb_typeof(r.players) = 'array' then r.players else '[]'::jsonb end) as y(x)
     where r.guild = p_guild and r.start_ms > ((extract(epoch from now()) - 14 * 86400) * 1000)::bigint
       and coalesce(btrim(x->>'n'), '') <> ''
     order by lower(btrim(x->>'n')), r.start_ms desc
  ),
  m as (
    select distinct on (lower(btrim(mm.name))) btrim(mm.name) as name, lower(btrim(mm.name)) as key, mm.role
      from public.nexloot_members mm
     where mm.guild = p_guild and coalesce(mm.level, 0) >= 60 and coalesce(mm.in_guild, true) and coalesce(btrim(mm.name), '') <> ''
     order by lower(btrim(mm.name))
  ),
  w as (
    select m.name, coalesce(s.server, (select c->>'server' from c)) as server, (select c->>'region' from c) as region,
           s.key is not null as recent, t.at, m.role is not distinct from 'H' as hl,
           coalesce(t.found and m.role is not distinct from 'H' and not coalesce(t.diag ? 'hl', false), false) as again
      from m left join seen s on s.key = m.key
      left join public.nexloot_wcl_chars t on t.guild = p_guild and t.key = m.key
     where t.key is null
        or (t.found and t.at < now() - case when s.key is not null then interval '6 hours' else interval '1 day' end)
        or (not t.found and t.at < now() - interval '1 day')
        or (t.found and m.role is not distinct from 'H' and not coalesce(t.diag ? 'hl', false))   -- (0.59.9b) Heiler einmal neu (Heilung über die Heiler-Rolle)
     order by again desc, t.at nulls first, s.key is null, m.name
     limit greatest(1, least(coalesce(n, 5), 10))
  )
  select case when count(*) = 0 then null
              else jsonb_agg(jsonb_build_object('n', w.name, 's', w.server, 'r', w.region)
                             || case when w.hl then '{"hl": true}'::jsonb else '{}'::jsonb end) end from w
$function$;
revoke all on function public.nexloot_wcl_need_chars(p_guild text, n integer) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_wcl_need_chars(p_guild text, n integer) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_wcl_need_codes(p_guild text, n integer)
 RETURNS text[]
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select array_agg(x.code order by x.start_ms desc)
    from (select code, start_ms from public.nexloot_wcl_reports where guild = p_guild and need order by start_ms desc limit greatest(1, least(n, 8))) x
$function$;
revoke all on function public.nexloot_wcl_need_codes(p_guild text, n integer) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_wcl_need_codes(p_guild text, n integer) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_wcl_need_pull(p_guild text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare x jsonb;
begin
  if to_regclass('public.nexloot_cons_fights') is null then return null; end if;
  if exists (select 1 from public.nexloot_wcl_state where guild = p_guild and pull_err_at > now() - interval '1 day') then return null; end if;
  with wf as (
    select r.code, (f->>'i')::int as fight, (f->>'s')::bigint as s, (f->>'d')::bigint as d, (r.start_ms + (f->>'s')::bigint) / 1000 as t
      from public.nexloot_wcl_reports r
      cross join lateral jsonb_array_elements(case when jsonb_typeof(r.fights) = 'array' then r.fights else '[]'::jsonb end) as y(f)
     where r.guild = p_guild and r.start_ms > ((extract(epoch from now()) - 21 * 86400) * 1000)::bigint
       and f->>'i' ~ '^[0-9]{1,9}$' and f->>'s' ~ '^[0-9]{1,15}$' and f->>'d' ~ '^[0-9]{1,15}$'
  )
  select jsonb_build_object('code', wf.code, 'fight', wf.fight, 's', wf.s, 'd', wf.d, 't', wf.t) into x
    from wf
   where not exists (select 1 from public.nexloot_wcl_pullf q where q.guild = p_guild and q.code = wf.code and q.fight = wf.fight
                       and (q.n > 0 or q.tries >= 3 or q.at > now() - interval '6 hours'))
     and not exists (select 1 from public.nexloot_wcl_pullf q where q.guild = p_guild and q.n > 0 and q.t between wf.t - 30 and wf.t + 30)
     and exists (select 1 from public.nexloot_cons_fights c where c.guild = p_guild and c.t between wf.t - 30 and wf.t + 30
                   and jsonb_typeof(c.miss) = 'array' and jsonb_array_length(c.miss) > 0)
   order by wf.t desc
   limit 1;
  return x;
end $function$;
revoke all on function public.nexloot_wcl_need_pull(p_guild text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_wcl_need_pull(p_guild text) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_wcl_perf(p_guild text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  perform public.nexloot_view_need(p_guild);
  return coalesce((
    select jsonb_agg(jsonb_build_object('n', t.name, 'v', t.best, 'md', t.median, 'm', t.metric, 'k', t.bosses,
             'z', (select r.zone from public.nexloot_wcl_reports r where r.guild = p_guild and r.zone_id = t.zone_id order by r.start_ms desc limit 1),
             'b', t.ranks, 'am', t.alt_metric, 'av', t.alt_best, 'at', (extract(epoch from t.at))::bigint) order by t.name)
      from public.nexloot_wcl_chars t
     where t.guild = p_guild and t.best is not null), '[]'::jsonb);
end $function$;
revoke all on function public.nexloot_wcl_perf(p_guild text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_wcl_perf(p_guild text) to anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_wcl_points(p_guild text, res jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare rl jsonb := res->'data'->'rateLimitData';
begin
  if jsonb_typeof(rl) is distinct from 'object' then return; end if;
  update public.nexloot_wcl_state
     set points = jsonb_build_object('limit', (rl->>'limitPerHour')::numeric, 'spent', round((rl->>'pointsSpentThisHour')::numeric, 1),
                                     'reset', (extract(epoch from now()))::bigint + coalesce((rl->>'pointsResetIn')::numeric, 3600)::bigint)
   where guild = p_guild;
exception when others then null;   -- (nur zur Anzeige)
end $function$;
revoke all on function public.nexloot_wcl_points(p_guild text, res jsonb) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_wcl_points(p_guild text, res jsonb) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_wcl_probe(p_api text, p_tok text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  r jsonb := public.nexloot_wcl_http(p_api, case when p_tok is null then null else 'Bearer ' || p_tok end, 'application/json',
               '{"query":"{ rateLimitData { limitPerHour pointsSpentThisHour } worldData { zones { id name } } }"}');
  st int := (r->>'status')::int;
  j jsonb;
  z jsonb;
begin
  begin j := (r->>'body')::jsonb; exception when others then j := null; end;
  if st <> 200 or jsonb_typeof(j) is distinct from 'object' or jsonb_typeof(j->'data') is distinct from 'object' then
    return jsonb_build_object('status', st, 'forever', false,
      'why', case when st = 200 then left(coalesce(j->'errors'->0->>'message', 'unerwartete Antwort'), 150) else public.nexloot_wcl_why(r) end);
  end if;
  z := case when jsonb_typeof(j->'data'->'worldData'->'zones') = 'array' then j->'data'->'worldData'->'zones' else '[]'::jsonb end;
  return jsonb_build_object('status', st,
    'forever', exists (select 1 from jsonb_array_elements(z) x(v) where x.v->>'name' ~* '(barrow deeps|hyjal summit)'),
    'zones', coalesce((select jsonb_agg(y.n order by y.i desc) from (
                         select x.v->>'name' as n, case when x.v->>'id' ~ '^[0-9]{1,9}$' then (x.v->>'id')::int else 0 end as i
                           from jsonb_array_elements(z) x(v) where coalesce(x.v->>'name', '') <> ''
                          order by 2 desc limit 3) y), '[]'::jsonb),
    'points', case when jsonb_typeof(j->'data'->'rateLimitData') = 'object' then j->'data'->'rateLimitData' end);
end $function$;
revoke all on function public.nexloot_wcl_probe(p_api text, p_tok text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_wcl_probe(p_api text, p_tok text) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_wcl_probe_text(p jsonb, p_forever_site boolean)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select case
    when (p->>'status')::int <> 200 then 'Fehler ' || (p->>'status') || ' (' || coalesce(p->>'why', '') || ')'
    else 'ok' || case when p_forever_site or (p->>'forever')::boolean then ', Forever-Raids: ' else ', aber ohne Forever-Raids (Raids dort: ' end
         || coalesce(nullif((select string_agg(x, ', ') from jsonb_array_elements_text(p->'zones') x), ''), 'keine')
         || case when p_forever_site or (p->>'forever')::boolean then '' else ' …)' end
         || coalesce(' · Punkte diese Stunde: ' || (p->'points'->>'pointsSpentThisHour') || ' von ' || (p->'points'->>'limitPerHour'), '')
  end
$function$;
revoke all on function public.nexloot_wcl_probe_text(p jsonb, p_forever_site boolean) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_wcl_probe_text(p jsonb, p_forever_site boolean) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_wcl_pulls(p_guild text, p_from bigint, p_to bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare who text; pub boolean;
begin
  if to_regprocedure('public.nexloot_cons_viewer(text)') is null then return '[]'::jsonb; end if;
  pub := coalesce((select s.value = 'true'::jsonb from public.nexloot_settings s where s.guild = p_guild and s.key = 'cons_public'), false);
  who := public.nexloot_cons_viewer(p_guild);
  if who is null or (who <> 'officer' and not pub) then
    raise exception 'NexLoot: Consumables je Bosskampf sehen nur Offiziere' using errcode = '42501';
  end if;
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 3 * 86400 then return '[]'::jsonb; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('t', f.t, 'c', f.code, 'i', f.fight,
             'r', (select coalesce(jsonb_object_agg(q.name, jsonb_build_object('a', to_jsonb(q.a), 'w', q.w, 'o', q.o, 'mi', q.mi, 'oi', q.oi)), '{}'::jsonb)
                     from public.nexloot_wcl_pull q where q.guild = p_guild and q.code = f.code and q.fight = f.fight))
             order by f.t)
      from public.nexloot_wcl_pullf f
     where f.guild = p_guild and f.n > 0 and f.t between p_from - 600 and p_to + 600), '[]'::jsonb);
end $function$;
revoke all on function public.nexloot_wcl_pulls(p_guild text, p_from bigint, p_to bigint) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_wcl_pulls(p_guild text, p_from bigint, p_to bigint) to anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_wcl_q_chars(chars jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
AS $function$
declare
  q text := 'query(';
  v jsonb := '{}'::jsonb;
  i int;
  x jsonb;
begin
  for i in 1 .. jsonb_array_length(chars) loop
    x := chars->(i - 1);
    q := q || case when i > 1 then ', ' else '' end || '$n' || i || ': String, $s' || i || ': String, $r' || i || ': String';
    v := v || jsonb_build_object('n' || i, x->>'n', 's' || i, x->>'s', 'r' || i, x->>'r');
  end loop;
  q := q || ') { characterData {';
  for i in 1 .. jsonb_array_length(chars) loop
    x := chars->(i - 1);
    q := q || ' c' || i || ': character(name: $n' || i || ', serverSlug: $s' || i || ', serverRegion: $r' || i || ')'
           || ' { name d: zoneRankings h: zoneRankings(metric: hps)'
           || case when x->>'hl' = 'true' then ' hh: zoneRankings(metric: hps, role: Healer)' else '' end || ' }';
  end loop;
  q := q || ' } rateLimitData { limitPerHour pointsSpentThisHour pointsResetIn } }';
  return jsonb_build_object('query', q, 'variables', v, 'chars', chars);
end $function$;
revoke all on function public.nexloot_wcl_q_chars(chars jsonb) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_wcl_q_chars(chars jsonb) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_wcl_q_details(codes text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
AS $function$
declare
  q text := 'query(';
  v jsonb := '{}'::jsonb;
  i int;
begin
  for i in 1 .. cardinality(codes) loop
    q := q || case when i > 1 then ', ' else '' end || '$c' || i || ': String';
    v := v || jsonb_build_object('c' || i, codes[i]);
  end loop;
  q := q || ') { reportData {';
  for i in 1 .. cardinality(codes) loop
    q := q || ' r' || i || ': report(code: $c' || i || ') { ...R }';
  end loop;
  q := q || ' } rateLimitData { limitPerHour pointsSpentThisHour pointsResetIn } }'
         || ' fragment R on Report { code title startTime endTime zone { id name } owner { name } fights(killType: Encounters) { id encounterID name kill startTime endTime'
         || ' fightPercentage size completeRaid friendlyPlayers } masterData { actors(type: "Player") { id name server subType } } }';
  return jsonb_build_object('query', q, 'variables', v, 'codes', to_jsonb(codes));
end $function$;
revoke all on function public.nexloot_wcl_q_details(codes text[]) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_wcl_q_details(codes text[]) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_wcl_q_list(c jsonb, p_all boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
AS $function$
declare
  lim int := 100;
  win bigint := case when p_all then 0 else ((extract(epoch from now()) - 45 * 86400) * 1000)::bigint end;
  sel text := '{ data { code title startTime endTime zone { id name } owner { name } } } } rateLimitData { limitPerHour pointsSpentThisHour pointsResetIn } }';
begin
  if c->>'user' is not null then
    return jsonb_build_object('query', 'query($user: Int, $limit: Int, $start: Float) { reportData { reports(userID: $user, limit: $limit, startTime: $start) ' || sel,
      'variables', jsonb_build_object('user', (c->>'user')::bigint, 'limit', lim, 'start', win), 'win', win, 'lim', lim, 'all', coalesce(p_all, false));
  end if;
  return jsonb_build_object('query', 'query($name: String, $server: String, $region: String, $limit: Int, $start: Float) { reportData { '
      || 'reports(guildName: $name, guildServerSlug: $server, guildServerRegion: $region, limit: $limit, startTime: $start) ' || sel,
    'variables', jsonb_build_object('name', c->>'name', 'server', c->>'server', 'region', c->>'region', 'limit', lim, 'start', win),
    'win', win, 'lim', lim, 'all', coalesce(p_all, false));
end $function$;
revoke all on function public.nexloot_wcl_q_list(c jsonb, p_all boolean) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_wcl_q_list(c jsonb, p_all boolean) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_wcl_q_pull(p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
AS $function$
begin
  return jsonb_build_object(
    'query', 'query($c: String, $f: [Int], $s: Float, $e: Float) { reportData { report(code: $c) {'
          || ' masterData { actors(type: "Player") { id name } }'
          || ' events(fightIDs: $f, startTime: $s, endTime: $e, dataType: CombatantInfo, limit: 500) { data } } }'
          || ' rateLimitData { limitPerHour pointsSpentThisHour pointsResetIn } }',
    'variables', jsonb_build_object('c', p->>'code', 'f', jsonb_build_array((p->>'fight')::int),
                                    's', (p->>'s')::numeric, 'e', (p->>'s')::numeric + greatest((p->>'d')::numeric, 1000)),
    'buf', p);
end $function$;
revoke all on function public.nexloot_wcl_q_pull(p jsonb) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_wcl_q_pull(p jsonb) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_wcl_secret(p_name text)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare v text;
begin
  begin
    execute 'select decrypted_secret from vault.decrypted_secrets where name = $1 limit 1' into v using p_name;
  exception when others then v := null;
  end;
  return nullif(btrim(coalesce(v, ''), E' \t\r\n'), '');   -- (beim Kopieren mitgenommene Leerzeichen und Zeilenenden weg)
end $function$;
revoke all on function public.nexloot_wcl_secret(p_name text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_wcl_secret(p_name text) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_wcl_setup(p_guild text, p_name text, p_server text, p_region text, p_user bigint DEFAULT NULL::bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  u public.nexloot_users;
  nm text := nullif(btrim(coalesce(p_name, '')), '');
  sv text := lower(btrim(coalesce(p_server, '')));
  rg text := lower(btrim(coalesce(p_region, '')));
begin
  u := public.nexloot_need_officer(p_guild);
  if nm is not null and (char_length(nm) > 48 or nm ~ '[<>"\\[:cntrl:]]') then raise exception 'NexLoot: ungültiger Gildenname'; end if;
  if sv = '' then sv := 'normal'; end if;
  if sv !~ '^[a-z0-9][a-z0-9-]{0,39}$' then raise exception 'NexLoot: ungültiger Server (z. B. normal, pvp, roleplay, roleplay-pvp)'; end if;
  if rg = '' then rg := 'eu'; end if;
  if rg !~ '^(eu|us|kr|tw|cn)$' then raise exception 'NexLoot: ungültige Region (eu, us, kr, tw oder cn)'; end if;
  if p_user is not null and (p_user < 1 or p_user > 9999999999) then raise exception 'NexLoot: ungültige Benutzer-Nummer'; end if;
  insert into public.nexloot_settings (guild, key, value, updated_by, updated_at)
    values (p_guild, 'wcl', jsonb_strip_nulls(jsonb_build_object('name', nm, 'server', sv, 'region', rg, 'user', p_user)), u.name, now())
    on conflict (guild, key) do update set value = excluded.value, updated_by = excluded.updated_by, updated_at = excluded.updated_at;
  return public.nexloot_wcl_logs(p_guild);
end $function$;
revoke all on function public.nexloot_wcl_setup(p_guild text, p_name text, p_server text, p_region text, p_user bigint) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_wcl_setup(p_guild text, p_name text, p_server text, p_region text, p_user bigint) to authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_wcl_slug(p text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select nullif(btrim(regexp_replace(regexp_replace(lower(coalesce(p, '')), '[''’]', '', 'g'), '[^a-z0-9]+', '-', 'g'), '-'), '')
$function$;
revoke all on function public.nexloot_wcl_slug(p text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_wcl_slug(p text) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_wcl_specs(z jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select jsonb_agg(distinct left(k->>'spec', 40))
    from jsonb_array_elements(case when jsonb_typeof(z->'rankings') = 'array' then z->'rankings' else '[]'::jsonb end) as q(k)
   where jsonb_typeof(k->'spec') = 'string'
$function$;
revoke all on function public.nexloot_wcl_specs(z jsonb) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_wcl_specs(z jsonb) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_wcl_src(c jsonb)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select case when c->>'user' is not null then 'u:' || (c->>'user')
              else 'g:' || lower(c->>'region') || '/' || lower(c->>'server') || '/' || lower(c->>'name') end
$function$;
revoke all on function public.nexloot_wcl_src(c jsonb) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_wcl_src(c jsonb) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_wcl_step(p_guild text, p_force boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  c jsonb;
  v_src text;
  st public.nexloot_wcl_state;
  frc boolean := coalesce(p_force, false);
  need_list boolean;
  pend int;
  did text;
  tok text;
  rs text;
begin
  perform public.nexloot_view_need(p_guild);
  if auth.uid() is null then raise exception 'NexLoot: bitte mit Discord anmelden' using errcode = '28000'; end if;
  if frc then perform public.nexloot_need_officer(p_guild); end if;
  if not pg_try_advisory_xact_lock(hashtext('nexloot_wcl'), hashtext(p_guild)) then
    return jsonb_build_object('did', 'busy', 'more', false);
  end if;
  c := public.nexloot_wcl_cfg(p_guild);
  v_src := public.nexloot_wcl_src(c);
  insert into public.nexloot_wcl_state (guild) values (p_guild) on conflict (guild) do nothing;
  select * into st from public.nexloot_wcl_state where guild = p_guild for update;
  if st.src is distinct from v_src then
    -- andere Gilde/Server/Benutzer eingestellt: von vorn
    delete from public.nexloot_wcl_reports where guild = p_guild;
    update public.nexloot_wcl_state set src = v_src, list_at = null, full_at = null, err = null, err_at = null, updated_at = now()
     where guild = p_guild returning * into st;
  end if;
  -- (0.54.4) eine Companion-App holt die Logs: Supabase fragt nicht selbst. „Jetzt abgleichen“: die App holt die
  -- Liste bei ihrer nächsten Runde (spätestens nach 2 Minuten)
  if public.nexloot_wcl_app_on(p_guild) then
    if frc then update public.nexloot_wcl_state set want_at = now() where guild = p_guild; end if;
    return jsonb_build_object('did', 'none', 'more', false);
  end if;
  -- (0.54.2) Warcraft Logs lässt Supabase gerade nicht durch: das macht der Browser eines Offiziers
  if st.blocked_until is not null and st.blocked_until > now() then
    return jsonb_build_object('did', 'browser', 'more', false, 'error', st.err);
  end if;
  -- nach einem Fehler kurz Ruhe (mit „Jetzt abgleichen“ nur 20 Sekunden)
  if st.err_at is not null and st.err_at > now() - (case when frc then interval '20 seconds' else interval '2 minutes' end) then
    return jsonb_build_object('did', 'wait', 'more', false, 'error', st.err);
  end if;
  need_list := st.list_at is null or st.list_at < now() - interval '15 minutes' or (frc and st.list_at < now() - interval '30 seconds');
  select count(*) into pend from public.nexloot_wcl_reports where guild = p_guild and need;
  if not need_list and pend = 0 then return jsonb_build_object('did', 'none', 'more', false); end if;
  -- Punkte fast aufgebraucht: Einzelheiten erst nach der vollen Stunde
  if not need_list and coalesce((st.points->>'limit')::numeric, 0) > 0
     and (st.points->>'spent')::numeric >= 0.9 * (st.points->>'limit')::numeric
     and coalesce((st.points->>'reset')::bigint, 0) > extract(epoch from now()) then
    return jsonb_build_object('did', 'wait', 'more', false,
      'error', 'NexLoot: Warcraft Logs: die Abfragen für diese Stunde sind fast aufgebraucht - der Rest kommt danach');
  end if;
  begin
    tok := public.nexloot_wcl_token(false);
    if tok is null then
      perform public.nexloot_wcl_token(true);
      did := 'token';
    elsif need_list then
      did := 'list';
      rs := public.nexloot_wcl_fetch_list(p_guild, c, st.full_at is null or st.full_at < now() - interval '1 day');
    else
      did := 'details';
      rs := public.nexloot_wcl_fetch_details(p_guild);
    end if;
  exception when others then
    -- 404 bzw. „human-challenge“: Anfragen aus dem Rechenzentrum werden nicht durchgelassen -> 6 Stunden der Browser
    if sqlerrm ~ 'antwortet mit Fehler 404' or sqlerrm ~* 'human-challenge' then
      update public.nexloot_wcl_state set err = left(sqlerrm, 300), err_at = now(), blocked_until = now() + interval '6 hours', updated_at = now()
       where guild = p_guild;
      return jsonb_build_object('did', 'browser', 'more', false, 'error', left(sqlerrm, 300));
    end if;
    update public.nexloot_wcl_state set err = left(sqlerrm, 300), err_at = now(), updated_at = now() where guild = p_guild;
    return jsonb_build_object('did', 'error', 'more', false, 'error', left(sqlerrm, 300));
  end;
  if rs = 'relogin' then
    update public.nexloot_wcl_token set until = now() where id = 1;   -- (0.54.3) neu anmelden, gemerkte Adresse bleibt
    did := 'token';
  end if;
  update public.nexloot_wcl_state set err = null, err_at = null, updated_at = now(),
         blocked_until = case when did in ('list', 'details') then null else blocked_until end
   where guild = p_guild;
  return jsonb_build_object('did', did, 'more',
    did = 'token' or exists (select 1 from public.nexloot_wcl_reports where guild = p_guild and need));
end $function$;
revoke all on function public.nexloot_wcl_step(p_guild text, p_force boolean) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_wcl_step(p_guild text, p_force boolean) to authenticated, service_role;
CREATE OR REPLACE FUNCTION public.nexloot_wcl_store_chars(p_guild text, chars jsonb, res jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  i int;
  x jsonb;
  r jsonb;
  z jsonb;
  d jsonb;
  h jsonb;
  hh jsonb;
  nd int;
  nh int;
  nhh int;
  dg jsonb;
  rl text;
  e text;
  b numeric;
  md numeric;
  rk jsonb;
  nb int;
  am text;
  ab numeric;
begin
  perform public.nexloot_wcl_points(p_guild, res);
  for i in 1 .. jsonb_array_length(chars) loop
    x := chars->(i - 1);
    r := res->'data'->'characterData'->('c' || i);
    if jsonb_typeof(r) is distinct from 'object' then
      select left(coalesce(max(er->>'message'), 'bei Warcraft Logs nicht gefunden'), 200) into e
        from jsonb_array_elements(case when jsonb_typeof(res->'errors') = 'array' then res->'errors' else '[]'::jsonb end) as q(er)
       where er::text ~ ('"c' || i || '"') or jsonb_typeof(res->'data'->'characterData') is distinct from 'object';
      insert into public.nexloot_wcl_chars as t (guild, key, name, server, region, found, err, at)
      values (p_guild, lower(x->>'n'), x->>'n', x->>'s', x->>'r', false, coalesce(e, 'bei Warcraft Logs nicht gefunden'), now())
      on conflict (guild, key) do update set name = excluded.name, server = excluded.server, region = excluded.region, found = false,
        err = excluded.err, at = now();   -- (eine frühere Wertung bleibt stehen)
      continue;
    end if;
    d := case when jsonb_typeof(r->'d') = 'object' then r->'d' when jsonb_typeof(r->'dps') = 'object' then r->'dps' end;   -- (0.54.5: dps)
    h := case when jsonb_typeof(r->'h') = 'object' then r->'h' when jsonb_typeof(r->'hps') = 'object' then r->'hps' end;
    select count(*) into nd from jsonb_array_elements(case when jsonb_typeof(d->'rankings') = 'array' then d->'rankings' else '[]'::jsonb end) as q(k)
     where jsonb_typeof(k->'rankPercent') = 'number';
    select count(*) into nh from jsonb_array_elements(case when jsonb_typeof(h->'rankings') = 'array' then h->'rankings' else '[]'::jsonb end) as q(k)
     where jsonb_typeof(k->'rankPercent') = 'number';
    -- (0.54.6) wie auf der Seite bei Warcraft Logs: die Standard-Wertung (meist „Damage“) - nur ohne sie die Heilung.
    -- Die jeweils andere kommt in den Tooltip. (0.59.9) Heiler laut NexLoot: die Heilung, wie Warcraft Logs sie für Heiler zeigt.
    select mm.role into rl from public.nexloot_members mm where mm.guild = p_guild and lower(btrim(mm.name)) = lower(btrim(x->>'n')) limit 1;
    -- (0.59.9b) Heiler: die Heilung in der Heiler-Rolle (hh) geht vor. Ohne Rolle wertet Warcraft Logs manchen Heiler unter einer
    -- Schadens-Spezialisierung - dann fehlte die Heilung ganz.
    hh := case when jsonb_typeof(r->'hh') = 'object' then r->'hh' end;
    select count(*) into nhh from jsonb_array_elements(case when jsonb_typeof(hh->'rankings') = 'array' then hh->'rankings' else '[]'::jsonb end) as q(k)
     where jsonb_typeof(k->'rankPercent') = 'number';
    dg := jsonb_strip_nulls(jsonb_build_object('nd', nd, 'nh', nh, 'nhh', case when r ? 'hh' then nhh end,
            'ds', public.nexloot_wcl_specs(d), 'hs', public.nexloot_wcl_specs(h), 'hhs', public.nexloot_wcl_specs(hh),
            'he', left(coalesce(h->>'error', (select max(er->>'message') from jsonb_array_elements(case when jsonb_typeof(res->'errors') = 'array'
                    then res->'errors' else '[]'::jsonb end) as q(er) where er->'path' @> jsonb_build_array('c' || i, 'h'))), 150),
            'hhe', left(coalesce(hh->>'error', (select max(er->>'message') from jsonb_array_elements(case when jsonb_typeof(res->'errors') = 'array'
                    then res->'errors' else '[]'::jsonb end) as q(er) where er->'path' @> jsonb_build_array('c' || i, 'hh'))), 150),
            'rl', rl, 'hl', case when x->>'hl' = 'true' then true end));   -- (hl: mit hh gefragt - dann nicht noch einmal)
    if rl = 'H' and nhh > 0 then h := hh; nh := nhh; end if;
    z := case when rl = 'H' and nh > 0 then h when nd > 0 or nh = 0 then d else h end;
    select count(*), avg((k->>'rankPercent')::numeric), avg(case when jsonb_typeof(k->'medianPercent') = 'number' then (k->>'medianPercent')::numeric end),
           coalesce(jsonb_agg(jsonb_build_object('b', left(coalesce(k->'encounter'->>'name', '?'), 60), 'p', round((k->>'rankPercent')::numeric, 1),
             'k', case when jsonb_typeof(k->'totalKills') = 'number' then (k->>'totalKills')::int end)), '[]'::jsonb)
      into nb, b, md, rk
      from jsonb_array_elements(case when jsonb_typeof(z->'rankings') = 'array' then z->'rankings' else '[]'::jsonb end) as q(k)
     where jsonb_typeof(k->'rankPercent') = 'number';
    if jsonb_typeof(z->'bestPerformanceAverage') = 'number' then b := (z->>'bestPerformanceAverage')::numeric; end if;
    if jsonb_typeof(z->'medianPerformanceAverage') = 'number' then md := (z->>'medianPerformanceAverage')::numeric; end if;
    am := null; ab := null;
    -- (0.59.9) bei Heilern laut NexLoot steht die Heilung oben - der Schaden dazu im Tooltip (wenn es eine Wertung gibt)
    if rl = 'H' and z is not distinct from h and z is distinct from d and d is not null and nd > 0 then
      am := 'dps';
      ab := case when jsonb_typeof(d->'bestPerformanceAverage') = 'number' then round((d->>'bestPerformanceAverage')::numeric, 1)
                 else (select round(avg((k->>'rankPercent')::numeric), 1) from jsonb_array_elements(d->'rankings') as q(k) where jsonb_typeof(k->'rankPercent') = 'number') end;
    end if;
    insert into public.nexloot_wcl_chars as t (guild, key, name, server, region, found, metric, best, median, zone_id, bosses, ranks, err,
                                               alt_metric, alt_best, diag, at)
    values (p_guild, lower(x->>'n'), x->>'n', x->>'s', x->>'r', true,
            case when z is not distinct from h and h is not null and z is distinct from d then 'hps'
                 when lower(coalesce(z->>'metric', '')) ~ '^[a-z]{2,20}$' then lower(z->>'metric') else 'dps' end,
            case when nb > 0 then round(b, 1) end, case when nb > 0 then round(md, 1) end,
            case when jsonb_typeof(z->'zone') = 'number' then (z->>'zone')::int end, nb, case when nb > 0 then rk end,
            case when nb = 0 then left(coalesce(z->>'error', 'noch keine Wertung'), 200) end, am, ab, dg, now())
    on conflict (guild, key) do update
       set name = excluded.name, server = excluded.server, region = excluded.region, found = true, metric = excluded.metric,
           best = excluded.best, median = excluded.median, zone_id = excluded.zone_id, bosses = excluded.bosses, ranks = excluded.ranks,
           err = excluded.err, alt_metric = excluded.alt_metric, alt_best = excluded.alt_best, diag = excluded.diag, at = now();
  end loop;
end $function$;
revoke all on function public.nexloot_wcl_store_chars(p_guild text, chars jsonb, res jsonb) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_wcl_store_chars(p_guild text, chars jsonb, res jsonb) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_wcl_store_details(p_guild text, codes text[], res jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  r jsonb;
  fl jsonb;
  pl jsonb;
  fr boolean;
  i int;
begin
  if jsonb_typeof(res->'data') is distinct from 'object' then
    raise exception 'NexLoot: Warcraft Logs: %', left(coalesce(res->'errors'->0->>'message', 'unerwartete Antwort'), 200);
  end if;
  perform public.nexloot_wcl_points(p_guild, res);
  for i in 1 .. cardinality(codes) loop
    r := res->'data'->'reportData'->('r' || i);
    if jsonb_typeof(r) is distinct from 'object' then
      -- gibt es (so) nicht mehr: dreimal versuchen, dann ohne Einzelheiten lassen
      update public.nexloot_wcl_reports
         set tries = tries + 1, need = tries + 1 < 3, fights = case when tries + 1 >= 3 then coalesce(fights, '[]'::jsonb) else fights end,
             players = case when tries + 1 >= 3 then coalesce(players, '[]'::jsonb) else players end, at = now()
       where guild = p_guild and code = codes[i];
      continue;
    end if;
    -- Bosse (ohne Trash und ohne „kompletter Durchlauf“)
    select coalesce(jsonb_agg(jsonb_build_object(
             'i', (f->>'id')::int, 'e', (f->>'encounterID')::int, 'n', left(f->>'name', 80),
             'k', coalesce((f->>'kill')::boolean, false),
             's', (f->>'startTime')::numeric::bigint,
             'd', greatest(0, (f->>'endTime')::numeric - (f->>'startTime')::numeric)::bigint,
             'p', case when f->>'fightPercentage' ~ '^-?[0-9]+(\.[0-9]+)?$' then round((f->>'fightPercentage')::numeric, 1) end,
             'z', case when f->>'size' ~ '^[0-9]{1,3}$' then (f->>'size')::int end,
             'm', case when jsonb_typeof(f->'friendlyPlayers') = 'array' then jsonb_array_length(f->'friendlyPlayers') else 0 end)
             order by (f->>'startTime')::numeric), '[]'::jsonb)
      into fl
      from jsonb_array_elements(case when jsonb_typeof(r->'fights') = 'array' then r->'fights' else '[]'::jsonb end) as y(f)
     where f->>'encounterID' ~ '^[0-9]{1,9}$' and (f->>'encounterID')::int > 0 and not coalesce((f->>'completeRaid')::boolean, false)
       and f->>'id' ~ '^[0-9]{1,9}$' and f->>'startTime' ~ '^[0-9]+(\.[0-9]+)?$' and f->>'endTime' ~ '^[0-9]+(\.[0-9]+)?$';
    select exists (select 1 from jsonb_array_elements(case when jsonb_typeof(r->'fights') = 'array' then r->'fights' else '[]'::jsonb end) as y(f)
                    where coalesce((f->>'completeRaid')::boolean, false) and coalesce((f->>'kill')::boolean, false))
      into fr;
    -- wer dabei war: bei den Bossen; ohne Bosse alle Spieler im Log
    with a as (
      select distinct on (lower(x->>'name')) (x->>'id')::int as id, left(x->>'name', 60) as n, left(x->>'subType', 30) as c, left(x->>'server', 60) as s
        from jsonb_array_elements(case when jsonb_typeof(r->'masterData'->'actors') = 'array' then r->'masterData'->'actors' else '[]'::jsonb end) as z(x)
       where x->>'id' ~ '^[0-9]{1,9}$' and coalesce(btrim(x->>'name'), '') <> ''
       order by lower(x->>'name'), (x->>'id')::int
    ), b as (
      select distinct (p #>> '{}')::int as id
        from jsonb_array_elements(case when jsonb_typeof(r->'fights') = 'array' then r->'fights' else '[]'::jsonb end) as y(f),
             jsonb_array_elements(case when jsonb_typeof(f->'friendlyPlayers') = 'array' then f->'friendlyPlayers' else '[]'::jsonb end) as w(p)
       where f->>'encounterID' ~ '^[0-9]{1,9}$' and (f->>'encounterID')::int > 0 and not coalesce((f->>'completeRaid')::boolean, false)
         and jsonb_typeof(p) = 'number' and (p #>> '{}') ~ '^[0-9]{1,9}$'
    )
    select coalesce(jsonb_agg(jsonb_build_object('n', a.n, 'c', a.c, 's', a.s) order by a.n), '[]'::jsonb) into pl
      from a where not exists (select 1 from b) or a.id in (select b.id from b);
    update public.nexloot_wcl_reports
       set fights = fl, players = pl, full_run = coalesce(fr, false), need = false, tries = 0, at = now(),
           end_ms = case when r->>'endTime' ~ '^[0-9]+(\.[0-9]+)?$' then (r->>'endTime')::numeric::bigint else end_ms end,
           -- (0.58.1) auch Titel, Beginn, Raid und wer hochgeladen hat - für Logs, die von Hand dazukamen
           title = coalesce(left(r->>'title', 200), title),
           start_ms = case when r->>'startTime' ~ '^[0-9]+(\.[0-9]+)?$' then (r->>'startTime')::numeric::bigint else start_ms end,
           zone_id = case when r->'zone'->>'id' ~ '^-?[0-9]{1,9}$' then (r->'zone'->>'id')::int else zone_id end,
           zone = coalesce(left(r->'zone'->>'name', 100), zone),
           owner = coalesce(left(r->'owner'->>'name', 100), owner)
     where guild = p_guild and code = codes[i];
  end loop;
end $function$;
revoke all on function public.nexloot_wcl_store_details(p_guild text, codes text[], res jsonb) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_wcl_store_details(p_guild text, codes text[], res jsonb) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_wcl_store_list(p_guild text, c jsonb, res jsonb, p jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  lim int := coalesce((p->>'lim')::int, 100);
  win bigint := coalesce((p->>'win')::bigint, 0);
  l jsonb;
  e text;
begin
  perform public.nexloot_wcl_points(p_guild, res);
  l := res->'data'->'reportData'->'reports'->'data';
  if jsonb_typeof(l) is distinct from 'array' then
    e := coalesce(res->'errors'->0->>'message', '');
    if c->>'user' is null and (e ~* '(guild|gilde)' or e = '') then
      raise exception 'NexLoot: Warcraft Logs kennt die Gilde „%“ (% · %) nicht - unter „Einstellungen“ Name, Region und Server prüfen',
        c->>'name', upper(c->>'region'), c->>'server';
    end if;
    if c->>'user' is not null and (e ~* '(user|benutzer)' or e = '') then
      raise exception 'NexLoot: Warcraft Logs kennt den Benutzer % nicht - unter „Einstellungen“ prüfen', c->>'user';
    end if;
    raise exception 'NexLoot: Warcraft Logs: %', left(coalesce(nullif(e, ''), 'unerwartete Antwort'), 200);
  end if;
  insert into public.nexloot_wcl_reports as t (guild, code, title, start_ms, end_ms, zone_id, zone, owner, need, tries, at)
  select p_guild, x.r->>'code', left(x.r->>'title', 200), (x.r->>'startTime')::numeric::bigint,
         case when x.r->>'endTime' ~ '^[0-9]+(\.[0-9]+)?$' then (x.r->>'endTime')::numeric::bigint end,
         case when x.r->'zone'->>'id' ~ '^-?[0-9]{1,9}$' then (x.r->'zone'->>'id')::int end,
         left(x.r->'zone'->>'name', 100), left(x.r->'owner'->>'name', 100), true, 0, now()
    from (select distinct on (y.r->>'code') y.r from jsonb_array_elements(l) as y(r) where jsonb_typeof(y.r) = 'object') as x(r)
   where x.r->>'code' ~ '^[A-Za-z0-9]{6,40}$' and x.r->>'startTime' ~ '^[0-9]+(\.[0-9]+)?$'
  on conflict (guild, code) do update
     set title = excluded.title, start_ms = excluded.start_ms, zone_id = excluded.zone_id, zone = excluded.zone, owner = excluded.owner,
         end_ms = excluded.end_ms,
         need = t.need or t.fights is null or t.end_ms is distinct from excluded.end_ms,
         tries = case when t.end_ms is distinct from excluded.end_ms then 0 else t.tries end,
         at = now();
  if jsonb_array_length(l) < lim then
    delete from public.nexloot_wcl_reports t
     where t.guild = p_guild and t.start_ms >= win and not t.manual   -- (0.58.1: von Hand hinzugefügte bleiben)
       and not exists (select 1 from jsonb_array_elements(l) as x(r) where x.r->>'code' = t.code);
  end if;
  update public.nexloot_wcl_state set list_at = now(), full_at = case when coalesce((p->>'all')::boolean, false) then now() else full_at end
   where guild = p_guild;
end $function$;
revoke all on function public.nexloot_wcl_store_list(p_guild text, c jsonb, res jsonb, p jsonb) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_wcl_store_list(p_guild text, c jsonb, res jsonb, p jsonb) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_wcl_store_pull(p_guild text, p jsonb, res jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  r jsonb := res->'data'->'reportData'->'report';
  v_code text := p->>'code';
  v_fight int := (p->>'fight')::int;
  n int := 0;
begin
  perform public.nexloot_wcl_points(p_guild, res);
  if jsonb_typeof(res->'data') is distinct from 'object' then
    update public.nexloot_wcl_state set pull_err = left(coalesce(res->'errors'->0->>'message', 'unerwartete Antwort'), 300), pull_err_at = now()
     where guild = p_guild;
  else
    delete from public.nexloot_wcl_pull where guild = p_guild and code = v_code and fight = v_fight;
    if jsonb_typeof(r) = 'object' then
      insert into public.nexloot_wcl_pull (guild, code, fight, name, a, w, o, mi, oi)
      select distinct on (act.name) p_guild, v_code, v_fight, act.name,
             coalesce((select array_agg(distinct coalesce(u->>'ability', u->>'abilityGameID', u->>'id')::int)
                         from jsonb_array_elements(case when jsonb_typeof(ev.e->'auras') = 'array' then ev.e->'auras' else '[]'::jsonb end) as w(u)
                        where coalesce(u->>'ability', u->>'abilityGameID', u->>'id') ~ '^[0-9]{1,9}$'), '{}'),
             case when ev.e->'gear'->15->>'temporaryEnchant' ~ '^[1-9][0-9]{0,8}$' then (ev.e->'gear'->15->>'temporaryEnchant')::int end,
             case when ev.e->'gear'->16->>'temporaryEnchant' ~ '^[1-9][0-9]{0,8}$' then (ev.e->'gear'->16->>'temporaryEnchant')::int end,
             case when jsonb_typeof(ev.e->'gear') = 'array' then coalesce(case when ev.e->'gear'->15->>'id' ~ '^[0-9]{1,9}$' then (ev.e->'gear'->15->>'id')::int end, 0) end,
             case when jsonb_typeof(ev.e->'gear') = 'array' then coalesce(case when ev.e->'gear'->16->>'id' ~ '^[0-9]{1,9}$' then (ev.e->'gear'->16->>'id')::int end, 0) end
        from jsonb_array_elements(case when jsonb_typeof(r->'events'->'data') = 'array' then r->'events'->'data' else '[]'::jsonb end) as ev(e)
        join (select (x->>'id')::int as id, left(btrim(x->>'name'), 60) as name
                from jsonb_array_elements(case when jsonb_typeof(r->'masterData'->'actors') = 'array' then r->'masterData'->'actors' else '[]'::jsonb end) as y(x)
               where x->>'id' ~ '^[0-9]{1,9}$' and coalesce(btrim(x->>'name'), '') <> '') as act
          on ev.e->>'sourceID' ~ '^[0-9]{1,9}$' and act.id = (ev.e->>'sourceID')::int
       where lower(coalesce(ev.e->>'type', '')) = 'combatantinfo'
       order by act.name;
      get diagnostics n = row_count;
    end if;
    update public.nexloot_wcl_state set pull_err = null, pull_err_at = null where guild = p_guild and pull_err is not null;
  end if;
  insert into public.nexloot_wcl_pullf (guild, code, fight, t, n, tries, at)
  values (p_guild, v_code, v_fight, case when p->>'t' ~ '^[0-9]{1,15}$' then (p->>'t')::bigint end, n, 1, now())
  on conflict (guild, code, fight) do update set n = excluded.n, t = coalesce(excluded.t, public.nexloot_wcl_pullf.t),
                                                  tries = public.nexloot_wcl_pullf.tries + 1, at = now();
end $function$;
revoke all on function public.nexloot_wcl_store_pull(p_guild text, p jsonb, res jsonb) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_wcl_store_pull(p_guild text, p jsonb, res jsonb) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_wcl_token(p_fetch boolean)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  cid_ text := public.nexloot_wcl_secret('wcl_client_id');
  sec_ text := public.nexloot_wcl_secret('wcl_client_secret');
  h text;
  t text;
  r jsonb;
  j jsonb;
  st int;
  u text;
  hst text;
  why_ text;
begin
  if cid_ is null or sec_ is null then
    raise exception 'NexLoot: Warcraft Logs ist noch nicht eingerichtet - in Supabase fehlt im Vault % (siehe LIES MICH)',
      case when cid_ is null and sec_ is null then 'wcl_client_id und wcl_client_secret' when cid_ is null then 'wcl_client_id' else 'wcl_client_secret' end;
  end if;
  h := encode(digest(convert_to(cid_ || ':' || sec_, 'UTF8'), 'sha256'), 'hex');
  select token into t from public.nexloot_wcl_token where id = 1 and cid = h and until > now() + interval '1 hour';
  if t is not null or not coalesce(p_fetch, false) then return t; end if;
  foreach u in array array['https://forever.warcraftlogs.com', 'https://www.warcraftlogs.com'] loop
    r := public.nexloot_wcl_http(u || '/oauth/token', 'Basic ' || replace(replace(encode(convert_to(cid_ || ':' || sec_, 'UTF8'), 'base64'), E'\n', ''), E'\r', ''),
                                 'application/x-www-form-urlencoded', 'grant_type=client_credentials');
    st := (r->>'status')::int;
    begin j := (r->>'body')::jsonb; exception when others then j := null; end;
    if jsonb_typeof(j) is distinct from 'object' then j := null; end if;
    if st = 200 and coalesce(j->>'access_token', '') <> '' then hst := u; exit; end if;
    exit when st in (400, 401);                -- Client ID oder Secret abgelehnt
    why_ := coalesce(why_ || ' / ', '') || replace(u, 'https://', '') || ': Fehler ' || st || ' (' || public.nexloot_wcl_why(r) || ')';
  end loop;
  if st in (400, 401) then
    raise exception 'NexLoot: Warcraft Logs lehnt Client ID oder Secret ab - im Vault wcl_client_id und wcl_client_secret prüfen (%)',
      left(coalesce(j->>'error', 'Fehler ' || st), 60);
  end if;
  if hst is null then
    raise exception 'NexLoot: Anmeldung bei Warcraft Logs fehlgeschlagen (%)', left(coalesce(why_, 'Fehler ' || st), 240);
  end if;
  t := j->>'access_token';
  insert into public.nexloot_wcl_token (id, cid, token, until, host, at)
    values (1, h, t, now() + make_interval(secs => least(greatest(coalesce((j->>'expires_in')::numeric, 86400), 7200), 400 * 86400)::double precision), hst, now())
    on conflict (id) do update set cid = excluded.cid, token = excluded.token, until = excluded.until, host = excluded.host, at = excluded.at;
  return t;
end $function$;
revoke all on function public.nexloot_wcl_token(p_fetch boolean) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_wcl_token(p_fetch boolean) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_wcl_why(r jsonb)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE
AS $function$
declare
  b text := coalesce(r->>'body', '');
  j jsonb;
  t text;
  s text;
begin
  begin j := b::jsonb; exception when others then j := null; end;
  if jsonb_typeof(j) = 'object' then
    t := coalesce(nullif(btrim(j->>'error_description'), ''), nullif(btrim(j->>'message'), ''), nullif(btrim(j->>'error'), ''),
                  nullif(btrim(j->'errors'->0->>'message'), ''));
    s := coalesce(left(regexp_replace(t, '\s+', ' ', 'g'), 160), 'Antwort ohne Text');
  elsif b ~* '<title' then
    t := btrim(regexp_replace(coalesce(substring(b from '(?i)<title[^>]*>([^<]*)</title>'), ''), '\s+', ' ', 'g'));
    s := 'Webseite' || case when t <> '' then ' „' || left(t, 80) || '“' else '' end;
  elsif btrim(b) <> '' then
    s := left(regexp_replace(btrim(b), '\s+', ' ', 'g'), 80);
  else
    s := 'leere Antwort';
  end if;
  if r->>'moved' is not null then
    s := s || ' · umgeleitet nach ' || left(r->>'moved', 100) || ' (dort auch direkt versucht)';
  elsif jsonb_array_length(coalesce(r->'loc', '[]'::jsonb)) > 0 then
    s := s || ' · umgeleitet nach ' || left(r->'loc'->>(jsonb_array_length(r->'loc') - 1), 100);
  end if;
  if coalesce((r->>'cf')::boolean, false) then s := s || ' · Cloudflare'; end if;
  return s;
end $function$;
revoke all on function public.nexloot_wcl_why(r jsonb) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_wcl_why(r jsonb) to service_role;
CREATE OR REPLACE FUNCTION public.nexloot_wcl_xstep(p_guild text, p_force boolean, p_kind text, p_status integer, p_res jsonb, p_via text, p_app text, p_by text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  app boolean := p_via = 'app';
  wo text := case when p_via = 'app' then 'in der Companion-App' else 'im Browser' end;
  c jsonb;
  v_src text;
  st public.nexloot_wcl_state;
  pl jsonb;
  e text;
  frc boolean := coalesce(p_force, false) and p_kind is null;
  need_list boolean;
  codes text[];
  q jsonb;
  k text;
  tok text;
  again text;
  chars jsonb;   -- (0.54.5)
  sub text;
  buf jsonb;     -- (0.59.3) Gegenprobe der Bosskämpfe
begin
  if not pg_try_advisory_xact_lock(hashtext('nexloot_wcl'), hashtext(p_guild)) then
    return jsonb_build_object('kind', 'busy');
  end if;
  c := public.nexloot_wcl_cfg(p_guild);
  v_src := public.nexloot_wcl_src(c);
  insert into public.nexloot_wcl_state (guild) values (p_guild) on conflict (guild) do nothing;
  select * into st from public.nexloot_wcl_state where guild = p_guild for update;
  if st.src is distinct from v_src then
    delete from public.nexloot_wcl_reports where guild = p_guild;
    update public.nexloot_wcl_state set src = v_src, list_at = null, full_at = null, err = null, err_at = null, bplan = null, aplan = null, updated_at = now()
     where guild = p_guild returning * into st;
  end if;
  -- (0.54.4) eine andere App ist gerade mitten in einer Abfrage: warten
  if app and p_kind is null and st.aplan is not null and st.aplan->>'app' is distinct from p_app
     and coalesce((st.aplan->>'at')::bigint, 0) > extract(epoch from now()) - 120 then
    return jsonb_build_object('kind', 'busy');
  end if;
  -- 1) Antwort aus dem Browser bzw. der App verarbeiten
  if p_kind is not null then
    pl := case when app then st.aplan else st.bplan end;
    if app then update public.nexloot_wcl_state set aplan = null where guild = p_guild and aplan->>'app' is not distinct from p_app;
    else update public.nexloot_wcl_state set bplan = null where guild = p_guild; end if;
    begin
      if pl is null or pl->>'kind' is distinct from p_kind or coalesce((pl->>'at')::bigint, 0) < extract(epoch from now()) - 300
         or (app and pl->>'app' is distinct from p_app) then
        raise exception 'NexLoot: Warcraft Logs: die Antwort passt nicht zur Abfrage - bitte noch einmal abgleichen';
      end if;
      if pl->>'sub' = 'pull' and p_status = 200 and jsonb_typeof(p_res) = 'object' then
        -- (0.59.3) Gegenprobe: was beim Pull drin war - auch eine Antwort mit Fehlern nur merken (einen Tag Pause), die Logs laufen weiter
        perform public.nexloot_wcl_store_pull(p_guild, pl->'buf', p_res);
      elsif p_status = 200 and jsonb_typeof(p_res) = 'object' and jsonb_typeof(p_res->'data') = 'object' then
        if p_kind = 'list' then
          perform public.nexloot_wcl_store_list(p_guild, c, p_res, pl);
        elsif pl->>'sub' = 'chars' then   -- (0.54.5) Best Perf. Avg
          perform public.nexloot_wcl_store_chars(p_guild, pl->'chars', p_res);
        else
          perform public.nexloot_wcl_store_details(p_guild, array(select jsonb_array_elements_text(pl->'codes')), p_res);
        end if;
        update public.nexloot_wcl_state set err = null, err_at = null, updated_at = now() where guild = p_guild;
        if app then   -- (0.54.4) diese App holt die Logs
          update public.nexloot_wcl_state set app_ok_at = now(), app_id = p_app, app_by = coalesce(p_by, app_by) where guild = p_guild;
        end if;
      elsif pl->>'sub' = 'pull' and coalesce(p_status, 0) not in (0, 401, 429) then   -- (0.59.3) Gegenprobe: Fehler nur merken
        perform public.nexloot_wcl_store_pull(p_guild, pl->'buf', jsonb_build_object('errors', jsonb_build_array(jsonb_build_object('message',
          'Fehler ' || p_status || ': ' || left(coalesce(p_res->>'text', p_res::text, ''), 200)))));
      else
        if p_status = 401 and coalesce(p_res::text, '') ~* 'opted into' then
          e := 'NexLoot: Warcraft Logs: der Client ist noch nicht für die neuen Grenzen freigeschaltet - bei forever.warcraftlogs.com im Profil unter „Web API“ „Use New Limits“ klicken';
        elsif p_status = 401 then
          if exists (select 1 from public.nexloot_wcl_token where id = 1 and at > now() - interval '2 minutes') then
            e := 'NexLoot: Warcraft Logs nimmt die Anmeldung nicht an (' || wo || ': ' || public.nexloot_wcl_why(jsonb_build_object('body', coalesce(p_res->>'text', p_res::text))) || ')';
          else
            update public.nexloot_wcl_token set until = now() where id = 1;   -- abgelaufen: neu anmelden und dieselbe Art Abfrage gleich noch einmal
            again := p_kind;
          end if;
        elsif p_status = 429 then
          e := 'NexLoot: Warcraft Logs: für diese Stunde sind die Abfragen aufgebraucht - später noch einmal versuchen';
        elsif coalesce(p_status, 0) = 0 then
          e := 'NexLoot: Warcraft Logs ist ' || case when app then 'von der Companion-App aus' else 'im Browser' end || ' nicht erreichbar ('
               || left(coalesce(p_res->>'text', case when app then 'Netzwerk' else 'Netzwerk oder CORS' end), 120) || ')';
        elsif p_status = 200 then
          e := 'NexLoot: Warcraft Logs: ' || left(coalesce(p_res->'errors'->0->>'message', 'unerwartete Antwort'), 200);
        else
          e := 'NexLoot: Warcraft Logs antwortet ' || case when app then 'der Companion-App' else 'im Browser' end || ' mit Fehler ' || p_status || ' ('
               || public.nexloot_wcl_why(jsonb_build_object('body', coalesce(p_res->>'text', p_res::text))) || ')';
        end if;
        if e is not null then raise exception '%', e; end if;
      end if;
    exception when others then
      update public.nexloot_wcl_state set err = left(sqlerrm, 300), err_at = now(), updated_at = now() where guild = p_guild;
      return jsonb_build_object('kind', 'error', 'error', left(sqlerrm, 300));
    end;
    select * into st from public.nexloot_wcl_state where guild = p_guild;
  end if;
  -- 2) die nächste Abfrage
  need_list := st.list_at is null or st.list_at < now() - interval '15 minutes' or (frc and st.list_at < now() - interval '30 seconds')
               or again is not distinct from 'list' or (st.want_at is not null and st.want_at > st.list_at);
  codes := public.nexloot_wcl_need_codes(p_guild, 4);
  -- (0.59.3) Gegenprobe der Bosskämpfe (vor der Best Perf. Avg; ein Fehler dort hält die Logs nie auf)
  if not need_list and codes is null then
    begin buf := public.nexloot_wcl_need_pull(p_guild); exception when others then buf := null; end;
  end if;
  -- (0.54.5) ist sonst nichts zu tun: Best Perf. Avg von Charakteren
  if not need_list and codes is null and buf is null then chars := public.nexloot_wcl_need_chars(p_guild, 5); end if;
  if not need_list and codes is null and buf is null and chars is null then return jsonb_build_object('kind', 'none'); end if;
  if not need_list and coalesce((st.points->>'limit')::numeric, 0) > 0
     and (st.points->>'spent')::numeric >= 0.9 * (st.points->>'limit')::numeric
     and coalesce((st.points->>'reset')::bigint, 0) > extract(epoch from now()) then
    return jsonb_build_object('kind', 'wait',
      'error', 'NexLoot: Warcraft Logs: die Abfragen für diese Stunde sind fast aufgebraucht - der Rest kommt danach');
  end if;
  begin
    tok := public.nexloot_wcl_token(true);   -- (die Anmeldung geht auch von Supabase aus)
  exception when others then
    update public.nexloot_wcl_state set err = left(sqlerrm, 300), err_at = now(), updated_at = now() where guild = p_guild;
    return jsonb_build_object('kind', 'error', 'error', left(sqlerrm, 300));
  end;
  if need_list then
    q := public.nexloot_wcl_q_list(c, st.full_at is null or st.full_at < now() - interval '1 day');
    k := 'list';
  elsif codes is not null then
    q := public.nexloot_wcl_q_details(codes);
    k := 'details';
  elsif buf is not null then   -- (0.59.3) für Browser/App eine Abfrage wie „details“
    q := public.nexloot_wcl_q_pull(buf);
    k := 'details';
    sub := 'pull';
  else
    q := public.nexloot_wcl_q_chars(chars);   -- (0.54.5) für Browser/App eine Abfrage wie „details“
    k := 'details';
    sub := 'chars';
  end if;
  if app then
    update public.nexloot_wcl_state
       set aplan = jsonb_build_object('kind', k, 'at', (extract(epoch from now()))::bigint, 'win', q->'win', 'lim', q->'lim', 'all', q->'all', 'codes', q->'codes', 'sub', sub, 'chars', q->'chars', 'buf', q->'buf', 'app', p_app)
     where guild = p_guild;
  else
    update public.nexloot_wcl_state
       set bplan = jsonb_build_object('kind', k, 'at', (extract(epoch from now()))::bigint, 'win', q->'win', 'lim', q->'lim', 'all', q->'all', 'codes', q->'codes', 'sub', sub, 'chars', q->'chars', 'buf', q->'buf')
     where guild = p_guild;
  end if;
  return jsonb_build_object('kind', k, 'api', public.nexloot_wcl_api(), 'token', tok,
    'query', q->>'query', 'variables', q->'variables',
    'pending', (select count(*) from public.nexloot_wcl_reports where guild = p_guild and need));
end $function$;
revoke all on function public.nexloot_wcl_xstep(p_guild text, p_force boolean, p_kind text, p_status integer, p_res jsonb, p_via text, p_app text, p_by text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_wcl_xstep(p_guild text, p_force boolean, p_kind text, p_status integer, p_res jsonb, p_via text, p_app text, p_by text) to service_role;

-- ---- Rechte
set check_function_bodies = off;
set client_min_messages = warning;
revoke all on table public.nexloot_app_codes from public, anon, authenticated;
grant all on table public.nexloot_app_codes to service_role;
revoke all on table public.nexloot_app_release from public, anon, authenticated;
grant all on table public.nexloot_app_release to service_role;
revoke all on table public.nexloot_app_tries from public, anon, authenticated;
grant all on table public.nexloot_app_tries to service_role;
revoke all on table public.nexloot_apps from public, anon, authenticated;
grant all on table public.nexloot_apps to service_role;
revoke all on table public.nexloot_boss_loot from public, anon, authenticated;
grant all on table public.nexloot_boss_loot to service_role;
revoke all on table public.nexloot_cons from public, anon, authenticated;
grant all on table public.nexloot_cons to service_role;
revoke all on table public.nexloot_cons_fights from public, anon, authenticated;
grant all on table public.nexloot_cons_fights to service_role;
revoke all on table public.nexloot_cons_skip from public, anon, authenticated;
grant all on table public.nexloot_cons_skip to service_role;
revoke all on table public.nexloot_gear from public, anon, authenticated;
grant all on table public.nexloot_gear to service_role;
revoke all on table public.nexloot_gear_names from public, anon, authenticated;
grant all on table public.nexloot_gear_names to service_role;
revoke all on table public.nexloot_keys from public, anon, authenticated;
grant all on table public.nexloot_keys to service_role;
revoke all on table public.nexloot_links from public, anon, authenticated;
grant all on table public.nexloot_links to service_role;
revoke all on table public.nexloot_members from public, anon, authenticated;
grant all on table public.nexloot_members to service_role;
revoke all on table public.nexloot_milestones from public, anon, authenticated;
grant all on table public.nexloot_milestones to service_role;
revoke all on table public.nexloot_notify_cfg from public, anon, authenticated;
grant all on table public.nexloot_notify_cfg to service_role;
revoke all on table public.nexloot_notify_dev from public, anon, authenticated;
grant all on table public.nexloot_notify_dev to service_role;
revoke all on table public.nexloot_notify_out from public, anon, authenticated;
grant all on table public.nexloot_notify_out to service_role;
revoke all on table public.nexloot_notify_setup from public, anon, authenticated;
grant all on table public.nexloot_notify_setup to service_role;
revoke all on table public.nexloot_prio from public, anon, authenticated;
grant all on table public.nexloot_prio to service_role;
revoke all on table public.nexloot_recipe_names from public, anon, authenticated;
grant all on table public.nexloot_recipe_names to service_role;
revoke all on table public.nexloot_recipes from public, anon, authenticated;
grant all on table public.nexloot_recipes to service_role;
revoke all on table public.nexloot_rh_cache from public, anon, authenticated;
grant all on table public.nexloot_rh_cache to service_role;
revoke all on table public.nexloot_secret from public, anon, authenticated;
grant all on table public.nexloot_secret to service_role;
revoke all on table public.nexloot_settings from public, anon, authenticated;
grant all on table public.nexloot_settings to service_role;
revoke all on table public.nexloot_setups from public, anon, authenticated;
grant all on table public.nexloot_setups to service_role;
revoke all on table public.nexloot_snapshots from public, anon, authenticated;
grant all on table public.nexloot_snapshots to service_role;
revoke all on table public.nexloot_state from public, anon, authenticated;
grant all on table public.nexloot_state to service_role;
revoke all on table public.nexloot_users from public, anon, authenticated;
grant all on table public.nexloot_users to service_role;
revoke all on table public.nexloot_votes from public, anon, authenticated;
grant all on table public.nexloot_votes to service_role;
revoke all on table public.nexloot_wcl_chars from public, anon, authenticated;
grant all on table public.nexloot_wcl_chars to service_role;
revoke all on table public.nexloot_wcl_pull from public, anon, authenticated;
grant all on table public.nexloot_wcl_pull to service_role;
revoke all on table public.nexloot_wcl_pullf from public, anon, authenticated;
grant all on table public.nexloot_wcl_pullf to service_role;
revoke all on table public.nexloot_wcl_reports from public, anon, authenticated;
grant all on table public.nexloot_wcl_reports to service_role;
revoke all on table public.nexloot_wcl_speed from public, anon, authenticated;
grant all on table public.nexloot_wcl_speed to service_role;
revoke all on table public.nexloot_wcl_state from public, anon, authenticated;
grant all on table public.nexloot_wcl_state to service_role;
revoke all on table public.nexloot_wcl_token from public, anon, authenticated;
grant all on table public.nexloot_wcl_token to service_role;
grant select on table public.nexloot_gear to anon, authenticated;
grant select on table public.nexloot_gear_names to anon, authenticated;
grant select on table public.nexloot_members to anon, authenticated;
grant select on table public.nexloot_milestones to anon, authenticated;
grant select on table public.nexloot_recipe_names to anon, authenticated;
grant select on table public.nexloot_recipes to anon, authenticated;
grant select on table public.nexloot_state to anon, authenticated;
drop policy if exists "nexloot lesen" on public.nexloot_gear;
create policy "nexloot lesen" on public.nexloot_gear for select to anon, authenticated using ((guild = ANY (( SELECT nexloot_view_guilds_pub() AS nexloot_view_guilds_pub)::text[])));
drop policy if exists "nexloot lesen" on public.nexloot_gear_names;
create policy "nexloot lesen" on public.nexloot_gear_names for select to anon, authenticated using ((guild = ANY (( SELECT nexloot_view_guilds_pub() AS nexloot_view_guilds_pub)::text[])));
drop policy if exists "nexloot lesen" on public.nexloot_members;
create policy "nexloot lesen" on public.nexloot_members for select to anon, authenticated using ((guild = ANY (( SELECT nexloot_view_guilds_pub() AS nexloot_view_guilds_pub)::text[])));
drop policy if exists "nexloot lesen" on public.nexloot_milestones;
create policy "nexloot lesen" on public.nexloot_milestones for select to anon, authenticated using ((guild = ANY (( SELECT nexloot_view_guilds_pub() AS nexloot_view_guilds_pub)::text[])));
drop policy if exists "nexloot lesen" on public.nexloot_recipe_names;
create policy "nexloot lesen" on public.nexloot_recipe_names for select to anon, authenticated using ((guild = ANY (( SELECT nexloot_view_guilds_pub() AS nexloot_view_guilds_pub)::text[])));
drop policy if exists "nexloot lesen" on public.nexloot_recipes;
create policy "nexloot lesen" on public.nexloot_recipes for select to anon, authenticated using ((guild = ANY (( SELECT nexloot_view_guilds_pub() AS nexloot_view_guilds_pub)::text[])));
drop policy if exists "nexloot lesen" on public.nexloot_state;
create policy "nexloot lesen" on public.nexloot_state for select to anon, authenticated using ((guild = ANY (( SELECT nexloot_view_guilds() AS nexloot_view_guilds)::text[])));
select cron.schedule('nexloot-speed', '3-59/10 * * * *', 'select public.nexloot_speed_step()');
notify pgrst, 'reload schema';

-- ---- Einrichtung
set check_function_bodies = off;
set client_min_messages = warning;
-- Einrichtung einer Gilde durch das Setup-Programm. Aufrufen kann nexloot_setup nur der Besitzer der Datenbank (SQL).
create table if not exists public.nexloot_first (
  guild text not null primary key,
  code_hash text not null,
  char_name text,
  until timestamp with time zone not null
);
alter table public.nexloot_first enable row level security;
revoke all on table public.nexloot_first from public, anon, authenticated, service_role;

-- Zeitzone der Gilde: danach richtet sich, welche Bosskämpfe zu einem Raidabend gehören
create or replace function public.nexloot_tz(p_guild text)
 returns text
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select coalesce((select s.value #>> '{}' from public.nexloot_settings s join pg_catalog.pg_timezone_names t on t.name = s.value #>> '{}' where s.guild = p_guild and s.key = 'tz'), 'Europe/Berlin')
$function$;
revoke all on function public.nexloot_tz(p_guild text) from public, anon, authenticated, service_role;

-- Gilde anlegen oder ändern: Schreib-Passwort, Warcraft Logs, Einmal-Link für den ersten Offizier, Schlüssel im Vault
create or replace function public.nexloot_setup(p jsonb)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public', 'extensions'
as $function$
declare
  g text := btrim(coalesce(p->>'guild', ''));
  pw text := coalesce(p->>'secret', '');
  sv text := lower(btrim(coalesce(p->>'server', '')));
  rg text := lower(btrim(coalesce(p->>'region', '')));
  k text;
  v text;
  vid uuid;
begin
  if char_length(g) < 1 or char_length(g) > 48 or g ~ '[[:cntrl:]<>"\\]' then raise exception 'NexLoot: ungültiger Gildenname'; end if;
  if pw <> '' then
    if char_length(pw) < 12 then raise exception 'NexLoot: Schreib-Passwort zu kurz'; end if;
    insert into public.nexloot_secret as s (guild, pw_hash) values (g, extensions.crypt(pw, extensions.gen_salt('bf')))
      on conflict (guild) do update set pw_hash = excluded.pw_hash, shared_off = false;
  elsif not exists (select 1 from public.nexloot_secret where guild = g) then raise exception 'NexLoot: Schreib-Passwort fehlt';
  end if;
  if sv <> '' then
    if sv !~ '^[a-z0-9][a-z0-9-]{0,39}$' or rg !~ '^(eu|us|kr|tw|cn)$' then raise exception 'NexLoot: ungültiger Server'; end if;
    insert into public.nexloot_settings (guild, key, value, updated_by)
      values (g, 'wcl', jsonb_build_object('name', coalesce(nullif(btrim(p->>'wcl_name'), ''), g), 'server', sv, 'region', rg), 'Einrichtung')
      on conflict (guild, key) do nothing;
  end if;
  if jsonb_typeof(p->'members_only') = 'boolean' then
    insert into public.nexloot_settings (guild, key, value, updated_by) values (g, 'members_only', p->'members_only', 'Einrichtung') on conflict (guild, key) do nothing;
  end if;
  if exists (select 1 from pg_catalog.pg_timezone_names t where t.name = p->>'tz') then
    insert into public.nexloot_settings (guild, key, value, updated_by) values (g, 'tz', p->'tz', 'Einrichtung') on conflict (guild, key) do update set value = excluded.value, updated_at = now();
  end if;
  if coalesce(p->>'code', '') <> '' then
    if char_length(p->>'code') < 20 then raise exception 'NexLoot: Einmal-Code zu kurz'; end if;
    insert into public.nexloot_first (guild, code_hash, char_name, until)
      values (g, encode(extensions.digest(p->>'code', 'sha256'), 'hex'), nullif(left(btrim(coalesce(p->>'char', '')), 64), ''), now() + interval '7 days')
      on conflict (guild) do update set code_hash = excluded.code_hash, char_name = excluded.char_name, until = excluded.until;
  end if;
  for k, v in select x.key, btrim(x.value) from jsonb_each_text(case when jsonb_typeof(p->'vault') = 'object' then p->'vault' else '{}'::jsonb end) x loop
    if k not in ('raidhelper_key', 'raidhelper_server', 'wcl_client_id', 'wcl_client_secret') then raise exception 'NexLoot: unbekannter Schlüssel'; end if;
    if v = '' then continue; end if;
    vid := null;
    execute 'select id from vault.secrets where name = $1' into vid using k;
    if vid is null then execute 'select vault.create_secret($1, $2, $3)' using v, k, 'NexLoot';
    else execute 'select vault.update_secret($1, $2)' using vid, v; end if;
  end loop;
  return jsonb_build_object('ok', true, 'guild', g);
end $function$;
revoke all on function public.nexloot_setup(p jsonb) from public, anon, authenticated, service_role;

-- Einmal-Link: Das erste Discord-Konto, das ihn öffnet, wird Offizier (und bekommt den Charakter des Gildenleiters)
create or replace function public.nexloot_first(p_guild text, p_code text)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public', 'extensions'
as $function$
declare
  u public.nexloot_users;
  f public.nexloot_first;
begin
  u := public.nexloot_touch(p_guild);
  select * into f from public.nexloot_first x where x.guild = p_guild for update;
  if not found or f.until < now() or f.code_hash <> encode(extensions.digest(coalesce(p_code, ''), 'sha256'), 'hex') then
    if u.role = 'officer' then return public.nexloot_me_json(p_guild, u); end if;                 -- (Link ein zweites Mal geöffnet)
    raise exception 'NexLoot: Dieser Link gilt nicht mehr. Im NexLoot Setup gibt es unter „Aktualisieren“ einen neuen.';
  end if;
  delete from public.nexloot_first x where x.guild = p_guild;
  update public.nexloot_users x set role = 'officer', unlocked_at = now() where x.guild = p_guild and x.discord_id = u.discord_id returning * into u;
  if f.char_name is not null then
    insert into public.nexloot_links as l (guild, char_name, discord_id, fav, set_by, ok, ok_by, ok_at)
      values (p_guild, f.char_name, u.discord_id, true, 'Einrichtung', true, 'Einrichtung', now())
      on conflict (guild, char_name) do nothing;
    perform public.nexloot_fix_fav(p_guild, u.discord_id);
  end if;
  return public.nexloot_me_json(p_guild, u);
end $function$;
revoke all on function public.nexloot_first(p_guild text, p_code text) from public, anon, authenticated, service_role;
grant execute on function public.nexloot_first(p_guild text, p_code text) to authenticated;
notify pgrst, 'reload schema';

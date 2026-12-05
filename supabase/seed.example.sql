-- Synthetic schema excerpt + sample rows for local development.
-- Every row below is fictional. Replace identifiers before any real use.

create extension if not exists pgcrypto;

-- ---------------------------------------------------------------------------
-- Plan graph: nodes point upward (routine -> quarter -> goal -> vision)
-- ---------------------------------------------------------------------------
create table if not exists plan_nodes (
  id            uuid primary key default gen_random_uuid(),
  user_id       uuid not null,
  layer         text not null check (layer in ('vision','goal','quarter','routine')),
  parent_id     uuid references plan_nodes(id),
  label         text not null,
  payload       jsonb not null default '{}'::jsonb,
  revision      int  not null default 1,
  created_at    timestamptz not null default now()
);

-- ---------------------------------------------------------------------------
-- Append-only facts
-- ---------------------------------------------------------------------------
create table if not exists routine_checks (
  id            uuid primary key default gen_random_uuid(),
  user_id       uuid not null,
  routine_id    uuid not null references plan_nodes(id),
  checked_on    date not null,
  value         numeric not null default 1,
  supersedes_id uuid references routine_checks(id),
  created_at    timestamptz not null default now()
);

create table if not exists journal_entries (
  id            uuid primary key default gen_random_uuid(),
  user_id       uuid not null,
  entry_on      date not null default current_date,
  body          text not null,
  source        text not null default 'web' check (source in ('web','bot','import')),
  created_at    timestamptz not null default now()
);

create table if not exists transactions (
  id            uuid primary key default gen_random_uuid(),
  user_id       uuid not null,
  occurred_on   date not null,
  amount        numeric(14,2) not null,
  currency      char(3) not null default 'USD',
  category      text,
  note          text,
  content_hash  text not null,
  unique (user_id, content_hash)          -- spreadsheet re-imports are idempotent
);

-- ---------------------------------------------------------------------------
-- AI proposals — the only path from model output into the plan
-- ---------------------------------------------------------------------------
create table if not exists proposals (
  id            uuid primary key default gen_random_uuid(),
  user_id       uuid not null,
  kind          text not null check (kind in ('weekly_review','plan_patch','experiment')),
  payload       jsonb not null,
  evidence_ids  uuid[] not null default '{}',
  status        text not null default 'pending' check (status in ('pending','accepted','edited','rejected')),
  decided_at    timestamptz,
  decision_note text,
  created_at    timestamptz not null default now()
);

-- Row-level security: one owner per row, enforced by the database.
alter table plan_nodes      enable row level security;
alter table routine_checks  enable row level security;
alter table journal_entries enable row level security;
alter table transactions    enable row level security;
alter table proposals       enable row level security;

create policy owner_all on plan_nodes      for all using (auth.uid() = user_id) with check (auth.uid() = user_id);
create policy owner_all on routine_checks  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);
create policy owner_all on journal_entries for all using (auth.uid() = user_id) with check (auth.uid() = user_id);
create policy owner_all on transactions    for all using (auth.uid() = user_id) with check (auth.uid() = user_id);
create policy owner_read on proposals      for select using (auth.uid() = user_id);

-- No UPDATE/DELETE policy on factual tables: corrections are new rows
-- that point at what they supersede.

-- ---------------------------------------------------------------------------
-- Sample data (fictional)
-- ---------------------------------------------------------------------------
insert into plan_nodes (id, user_id, layer, label, payload) values
  ('00000000-0000-4000-8000-000000000001', gen_random_uuid(), 'goal',    'Ship one internal tool used daily', '{"horizon":"2026"}'),
  ('00000000-0000-4000-8000-000000000002', gen_random_uuid(), 'quarter', 'Finish and delete',                 '{"window":"Q4-2026"}'),
  ('00000000-0000-4000-8000-000000000003', gen_random_uuid(), 'routine', 'Deep hour on the quarter objective', '{"cadence":"weekdays","weight":3}');

insert into journal_entries (user_id, entry_on, body, source) values
  (gen_random_uuid(), '2026-11-03', 'Shipped the importer. Two edge cases left, both cosmetic.', 'bot'),
  (gen_random_uuid(), '2026-11-04', 'Skipped the long run; knee still complaining after Tuesday.', 'web');

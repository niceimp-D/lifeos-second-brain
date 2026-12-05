<div align="center">

# 🧠 LifeOS — a second brain that actually closes the loop

**Plain-text life plan → daily check-ins → weekly AI review → a revised plan. Every week.**

LifeOS turns a hand-written life plan into a living system: routines, journal, finances and to-dos
accumulate append-only, while an AI layer reads the accumulated record and *proposes* changes. A
human approves every change. Nothing is overwritten, nothing is silently edited.

[![License: MIT](https://img.shields.io/badge/license-MIT-0b0b0b.svg)](LICENSE)
[![React](https://img.shields.io/badge/react-18-61dafb.svg)](https://react.dev)
[![Supabase](https://img.shields.io/badge/postgres-supabase-3ecf8e.svg)](https://supabase.com)
[![Bot](https://img.shields.io/badge/telegram-bot-26a5e4.svg)](https://core.telegram.org/bots)
[![Plan format](https://img.shields.io/badge/plan-TOML-9c4221.svg)](#the-plan-is-a-file)
[![AI](https://img.shields.io/badge/AI-Grok%20%C2%B7%20xAI-111111.svg)](https://x.ai)

</div>

> **Reference implementation with synthetic data.** Generalised from a personal system that has run
> daily for months. Contains example schema, an example plan and sample rows only — no personal
> entries, no credentials, no third-party data. The repository is a **design reference**, not a
> running app; see [Implementation status](#implementation-status).

---

## Implementation status

`Implemented` — the artefact is in this repository and can be inspected here.
`Verified` — a check was actually run and its result is stated.
`Planned` — described here but **not** present in this repository.
Last checked: 2026-12-05.

| Area | Status | What is actually here / how it was checked |
|---|---|---|
| Four-layer plan format and a complete synthetic plan | **Implemented · Verified** | `sample_config.toml` — parses as TOML 1.0 with 8 top-level keys (`vision`, `goals`, `quarters`, `routines`, …) |
| Data model, append-only rules, approval gate | **Implemented · Verified** | `docs/architecture.md` plus `supabase/seed.example.sql`; the DDL excerpt reads correctly but was **not** executed against a Postgres instance |
| RLS policies (`auth.uid() = user_id`) | **Planned · unverified** | Written in the SQL excerpt; Supabase-specific behaviour is not tested here |
| Web app (React/Vite), Telegram bot, scheduler | **Planned** | No application code in this repository |
| Weekly review job and its JSON contract (`moved[]`, `stalled[]`, `experiment`, `plan_candidates[]`) | **Planned** | Contract is described; the offline fixture the README mentions is **not** shipped |
| Grok / xAI weekly synthesis and plan diffs | **Planned** | No xAI call, prompt or response sample in this repository |
| Grok Build as a development tool | **Not evidenced** | No prompts, transcripts or commit provenance here |

**Provenance note:** "generalised from a personal system that has run daily for months" refers to a
private system that is not part of this repository. Nothing here lets a reader verify that history,
so treat it as context, not as a measured result.

---

## The problem with "life dashboards"

Most personal dashboards are write-only: you log mood, steps, expenses, habits — and nothing comes
back. The plan that motivated the logging is never revisited, so the system documents a life that
already drifted.

LifeOS is built around a loop instead:

```
   plan (TOML)  ──►  daily capture  ──►  accumulated record  ──►  weekly AI review
        ▲                                                              │
        └──────────────  human-approved plan diff  ◄───────────────────┘
```

The AI never edits the plan. It emits a **diff proposal** with evidence links into the record; the
operator accepts, edits or rejects it. The proposal, the decision and the reason are all kept, so
next quarter you can see not just what you planned, but why you changed your mind.

---

## The plan is a file

The plan is a TOML document in four layers, versioned in git (and mirrored into an Obsidian vault,
so it is readable on a phone and diffable in a PR):

| Layer | Question it answers | Typical horizon |
|---|---|---|
| `vision` | Who am I trying to become? | 10 years |
| `goals` | What must be true by the end of the year? | 1 year |
| `quarters` | What am I actually doing this quarter? | 3 months |
| `routines` | What happens on a normal Tuesday? | daily / weekly |

See [`sample_config.toml`](sample_config.toml) for a complete synthetic plan.

---

## Architecture

```mermaid
flowchart LR
    subgraph Surfaces
        WEB[React web app<br/>Vite · Tailwind]
        BOT[Telegram bot<br/>zero-dep Node]
        OBS[(Obsidian vault<br/>markdown mirror)]
    end

    subgraph Core
        API[Edge functions / REST]
        DB[(Postgres<br/>append-only tables<br/>RLS by owner)]
        JOBS[Scheduler<br/>04:30 remind · 21:30 digest]
    end

    subgraph AI["AI layer (proposal only)"]
        COL[Collector<br/>record → compact context]
        SYN[Grok synthesis<br/>weekly review · plan diffs]
        GATE{Human approval<br/>gate}
    end

    WEB --> API --> DB
    BOT --> API
    DB --> JOBS --> BOT
    DB --> COL --> SYN --> GATE
    GATE -- accepted --> DB
    GATE -- rejected --> DB
    DB -. nightly export .-> OBS
    OBS -. edited plan .-> API
```

### Data rules

1. **Append-only.** `routine_checks`, `journal_entries`, `transactions`, `todos_events` have no
   `UPDATE`/`DELETE` policy. A correction is a new row that supersedes the old one by `supersedes_id`.
2. **Owner-scoped RLS.** Every table carries `user_id` and a policy `auth.uid() = user_id`. The
   service role is used only by the scheduler.
3. **Everything has a source.** AI proposals store the record ids they were derived from
   (`evidence_ids[]`), so a suggestion can always be traced back to the entries that produced it.
4. **The vault is a mirror.** Obsidian files are generated; editing one triggers a normal import
   path with the same validation as the web editor.

---

## Features

| Area | What it does |
|---|---|
| Morning check-in | 04:30 reminder with today's routines; reply `1 3 5` or `all` to tick items |
| Evening digest | 21:30 summary: completion rate, spend today, tomorrow's plan, one open question |
| Natural-language capture | `coffee 4.50`, `journal: slept badly, shipped the migration`, `todo: renew passport by Friday` |
| Finance import | Upload a spreadsheet export; column mapping is remembered; duplicates rejected by hash |
| Plan editor | Four-layer editor with diffs, change reasons and a "review gate" before a new quarter starts |
| Weekly review | Grok reads the week's record and writes: what moved, what stalled, one experiment for next week |
| Calendar awareness | Read-only ICS sync detects double-bookings against planned routine blocks |
| Obsidian export | Nightly markdown export with wikilinks between plan nodes, entries and reviews |

---

## How Grok / xAI fits in

**Status:** in this repository Grok appears as a design decision. The review job, the plan-diff loop
and the Bot schedule are **Planned**; no model call is implemented here (see
[Implementation status](#implementation-status)).

- **Weekly synthesis with long context.** Grok receives the week's journal, checks, spend and plan
  diff in one call and returns a structured review (JSON: `moved[]`, `stalled[]`, `experiment`,
  `plan_candidates[]`). Long context matters: a quarter of entries does not fit in a small window,
  and summarising first loses exactly the contradictions worth surfacing.
- **Plan diffs as reviewable proposals.** Grok proposes TOML patches with `evidence_ids`. The UI
  renders them as a normal diff; accepting one writes a new plan revision and records the proposal id.
- **Grok Bot as the ambient assistant.** Scheduled jobs (morning brief, weekly review, "what did I
  say about this in March?") run on a Grok Bot machine, so the web app holds no model credentials.
- **Grok for reading, not deciding.** The prompt contract forbids the model from mutating state; it
  can only emit a proposal object that fails schema validation if it tries anything else.

---

## Quickstart — reference stack (not runnable from this repository)

> **What this is.** The steps show how the full system is assembled (`supabase start`, web app, bot).
> This repository ships the plan, a schema excerpt and one seed file; there is no `package.json`, no
> migrations directory and no bot code, so the sequence stops after `supabase db reset`.

```bash
git clone https://github.com/niceimp-D/lifeos-second-brain.git
cd lifeos-second-brain

# 1. Database
supabase start
supabase db reset                       # applies migrations + supabase/seed.example.sql

# 2. Web app
cp .env.example .env                    # VITE_SUPABASE_URL / VITE_SUPABASE_ANON_KEY
npm install && npm run dev              # http://localhost:5173

# 3. Bot (optional)
docker compose up -d bot                # needs TELEGRAM_BOT_TOKEN + service role key
```

Try the loop with the seeded synthetic data:

1. Open **Today** — 6 routines from `sample_config.toml`, two already checked.
2. Post `coffee 3.20` in the bot → appears in **Finance** within a second.
3. Run `npm run review:week -- --dry-run` → see the JSON review Grok would return (uses a fixture
   when no API key is set, so the pipeline is testable offline).
4. Accept one `plan_candidates` item → a plan revision is written with `source_proposal_id`.

---

## Repository layout

```
.
├── sample_config.toml            # synthetic four-layer plan
├── supabase/
│   └── seed.example.sql          # schema excerpt + sample rows
├── docs/
│   └── architecture.md           # data model, approval gate, scheduling
└── README.md
```

---

## Tech stack

| Layer | Choice | Why |
|---|---|---|
| Web | React 18 + Vite + Tailwind | Fast local dev, static deploy, no server to babysit |
| Data | Postgres (Supabase) + RLS | Relational plan graph, row-level ownership, free tier is enough |
| Bot | Node 24, zero dependencies | Runs in a 60 MB container on a home box |
| Plan | TOML | Human-editable, diff-friendly, parseable without a schema registry |
| Vault | Obsidian markdown | Works offline, readable for the next 30 years |
| AI | xAI Grok API | Long-context synthesis, structured JSON output |

---

## Honest limitations

- The system is single-operator by design. Multi-user would need real membership, not just `user_id`.
- The weekly review is only as good as the record. Empty weeks produce polite emptiness.
- Markdown mirroring is one-way by default; two-way editing needs the import validator to stay strict.
- Supabase free-tier limits are fine for years of personal text, not for a team.

## Roadmap

- [ ] Proposal inbox with side-by-side plan diff and evidence preview
- [ ] Habit-level streak analytics that respect planned rest days
- [ ] Encrypted export bundle (age) for archival

## License

MIT — see [LICENSE](LICENSE).

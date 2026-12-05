# Architecture notes

## Data model in one picture

```mermaid
erDiagram
    PLAN_NODES ||--o{ PLAN_NODES : "parent"
    PLAN_NODES ||--o{ ROUTINE_CHECKS : "checked"
    PROPOSALS ||--o{ PLAN_NODES : "proposes patch"
    JOURNAL_ENTRIES }o--o{ PROPOSALS : "evidence"
    TRANSACTIONS }o--o{ PROPOSALS : "evidence"

    PLAN_NODES {
      uuid id
      text layer
      uuid parent_id
      int  revision
    }
    ROUTINE_CHECKS {
      uuid id
      date checked_on
      uuid supersedes_id
    }
    PROPOSALS {
      uuid id
      jsonb payload
      uuid[] evidence_ids
      text status
    }
```

## The proposal schema

The AI layer may only emit this object. Anything else fails validation and is logged as a
`model_contract_violation` — it never reaches the plan.

```json
{
  "kind": "plan_patch",
  "summary": "Move the long run to day 1 of travel weeks",
  "evidence_ids": ["3f1c…", "9a02…"],
  "patch": [
    { "op": "replace", "path": "/routines/R-03/cadence", "value": "daily_or_travel_day1" }
  ],
  "confidence": 0.62,
  "risk": "low",
  "why_now": "three missed long runs, all in travel weeks"
}
```

Rules enforced by the gate:

1. `patch` is a JSON-Patch subset: `replace`, `add`, `remove` on plan paths only.
2. `evidence_ids` must all exist and belong to the owner.
3. `confidence < 0.5` renders as "consider later", not as a recommendation.
4. Accepting a proposal writes a new plan revision with `source_proposal_id` and never mutates history.

## Scheduling

| Job | Time (owner TZ) | What it does |
|---|---|---|
| Morning reminder | 04:30 | Today's routines + yesterday's miss, one message |
| Evening digest | 21:30 | Completion rate, spend, tomorrow's first block |
| Weekly review | Sun 20:00 | Collect → Grok → proposal rows → notify |
| Calendar sync | every 30 min | Read-only ICS, detect planned-block collisions |
| Obsidian export | 23:30 | Markdown mirror with wikilinks |

Jobs are idempotent: each writes a `job_runs` row keyed by `(job, target_date)` so a restart never
double-posts.

## Why append-only

A second brain that rewrites its own history is unauditable. Append-only rows plus `supersedes_id`
give you: "what did I believe on 3 March, and when did that change?" — which is exactly the question
a quarterly review needs to answer.

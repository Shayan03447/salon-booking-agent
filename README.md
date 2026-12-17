# Salon Booking Agent

A multi-tenant AI booking agent for hair salons that run Facebook and Instagram
ads. It answers customer DMs at any hour, quotes prices only from the salon's own
price list, takes reservations without double booking, and lets staff confirm
a booking only after they have checked the deposit.

The same set of n8n workflows serves every salon. A salon is a row in
`tenants`, so adding a client is a configuration change and needs no new
workflow.

The design comes from **699 real Instagram and Facebook DM conversations**
across three salons. The prices, policies, guardrails and the agent's tone are
taken from what the human agents actually wrote, not invented.

> **Source of truth:** [docs/FRD.md](docs/FRD.md), the functional requirements
> document. If this README and the FRD disagree, the FRD wins.

---

## Status

The project is working toward **Level A (demo)**: a local, end-to-end demo
driven by a Streamlit simulator in place of Meta, recorded for prospective
clients. No real customers are involved at this level.

| Area | State |
|---|---|
| Requirements ([FRD](docs/FRD.md) v1.1) | Written |
| Docker stack (Postgres 16 + pgvector, n8n), pinned versions | Done |
| Migration runner + schema migrations `0001`–`0009` | Done |
| Knowledge bases for two salons (kept private; [kb/example-salon.md](kb/example-salon.md) shows the format) | Done |
| Chat analysis pipeline ([tools/](tools/)) | Done |
| n8n workflows WF0–WF8 (FRD §5.2) | Not started. [n8n/salon-booking-agent.json](n8n/salon-booking-agent.json) is the earlier single-workflow prototype |
| KB loader for the new schema | Needs updating: [tools/load_kb.py](tools/load_kb.py) still targets the old `tenants`/`kb` tables |
| Streamlit simulator (FRD §6.18) | Not started |
| Eval suite (`evals/`, FRD §14.3) | Not started |

Release levels (FRD §17):

- **A (Demo):** local only, simulator at both ends, fake customers.
- **B (Pilot):** one real salon on real Meta, public HTTPS, Telegram staff alerts.
- **C (Production):** several paying salons, CI gates, runbooks.

---

## How it works

```
Customer DM ─► WF1 Ingest ─► verify signature ─► store event once ─► 200 OK
                                  │
                                  └─► (after a 4 s quiet period) WF2 Processor
                                        lock conversation ─► state = human? stop
                                        agent + tools ─► output guard ─► outbox
                                                                  │
                                         WF3 Sender ◄─────────────┘ ─► Meta Graph API
Staff ◄── notification ──► WF4 signed action links (approve deposit, resume bot)
WF5 Sweeper (every 60 s): retries, stuck locks, expired holds, reminders
WF7 Error handler: every failure alerts the operator
```

Design principles from FRD §4 that shape the code:

- **The LLM talks, code decides.** Prices, availability, booking and deposit
  status, and handoff state are set only by code or by staff, never by the model.
- **Postgres is the source of truth, and also the queue and the lock.** Google
  Sheets and Google Calendar are one-way mirrors (Level B).
- **Exactly one reply per batch.** Events are stored first and processed second,
  and outbound messages are deduplicated by key, so Meta retries and bursts of
  quick messages never produce duplicate replies.
- **Tenants are isolated in code.** `tenant_id` comes from the webhook, never from
  model output. The `kb` table refuses any row whose metadata names a different
  tenant.
- **The database enforces the rules.** An `EXCLUDE` constraint on `bookings` rules
  out double booking, and `services` is the only place prices come from.
- **No silent failure.** Every failure ends in a visible state (`dead`, `failed`,
  `human`) that has an owner and raises an alert.

---

## Repository layout

| Path | Contents |
|---|---|
| [docs/FRD.md](docs/FRD.md) | Requirements, data model, error handling, operations, acceptance tests |
| [docs/n8n-workflow.md](docs/n8n-workflow.md) | Node-by-node notes for the earlier prototype (superseded by the FRD) |
| [sql/00-create-n8n-database.sql](sql/00-create-n8n-database.sql) | Creates n8n's own database the first time the Postgres volume starts |
| [sql/migrations/](sql/migrations/) | Numbered schema migrations, applied by `tools/migrate.py` |
| [kb/](kb/) | A made-up example knowledge base. The real per-salon KBs contain client business data and are not published |
| [prompts/](prompts/) | Agent system prompt and the evidence behind each rule |
| [n8n/](n8n/) | Prototype workflow JSON and its import guide |
| [tools/](tools/) | Migration runner, KB chunking/loading, chat analysis scripts |
| `data/` | Generated, **gitignored**. Contains real customer PII |

### Schema (migrations)

| Migration | Adds |
|---|---|
| `0001_extensions` | `vector`, `pg_trgm` (fuzzy service names), `btree_gist` (booking overlap check) |
| `0002_drop_legacy_tables` | Removes the old prototype tables, but refuses if any of them still has data |
| `0003_tenants` | One row per salon: timezone, languages, deposit rules, business hours, notify channel |
| `0004_locations_resources_service` | Studios, bookable chairs, and `services`, the only source of prices |
| `0005_conversations` | One row per customer, salon and platform, with state, stage, ad attribution and lock |
| `0006_inbound_outbound` | `inbound_events` (each stored once) and `outbound_messages` (the outbox) |
| `0007_bookings` | Reservations with hold expiry, deposit status, and no-overlap constraint |
| `0008_kb` | Knowledge-base chunks with 1536-dim embeddings, tenant-checked metadata |
| `0009_staff` | Staff notifications, one-time action tokens, audit trail |

---

## Local setup

Requires **Docker** and **Python 3.11+**. The commands below are for PowerShell.

### 1. Configure

```powershell
pip install -r requirements.txt
Copy-Item .env.example .env
```

Fill in `.env`:

| Variable | Value |
|---|---|
| `POSTGRES_PASSWORD` | Any strong password. Use the same one inside `DATABASE_URL` |
| `N8N_ENCRYPTION_KEY` | `python -c "import secrets; print(secrets.token_hex(32))"`. **Back it up**: losing it loses every n8n credential |
| `OPENAI_API_KEY` | Your OpenAI key (used for embeddings and the chat model) |
| `META_APP_SECRET`, `META_VERIFY_TOKEN` | At Level A, any random strings. The simulator signs webhooks with the same secret n8n checks |

### 2. Start the stack

```powershell
docker compose up -d
```

| Service | From the host | From inside n8n |
|---|---|---|
| Postgres (`salonbot` + `n8n` databases) | `127.0.0.1:5433` | `postgres:5432` |
| n8n editor and webhooks | http://localhost:5679 | — |

Both ports bind to `127.0.0.1` only. n8n stores its own workflows, credentials
and executions in the separate `n8n` database, and runs in UTC.

### 3. Apply migrations

```powershell
python tools/migrate.py --status   # list applied and pending, change nothing
python tools/migrate.py            # apply pending migrations
```

The runner applies each file in its own transaction and records a checksum in
`schema_migrations`. It holds an advisory lock so two runs cannot overlap.
It refuses to run if an applied file was edited later or if a new file is
numbered below one that is already applied. **Never edit an applied migration.
Add a new one instead.**

> Postgres runs `sql/00-create-n8n-database.sql` only when the volume is empty.
> If you have an older `pg_data` volume and n8n can't find its database, create
> it yourself:
> `docker exec cs-postgres psql -U salonbot -d salonbot -c "CREATE DATABASE n8n;"`

---

## Knowledge base

Each salon has a markdown KB in [kb/](kb/); this public copy includes only a made-up example. Following FRD decision D-11,
**prices come only from the `services` table**, not from the KB. The KB covers
policies, FAQs, hours and aftercare.

To turn a KB file into retrieval chunks:

```powershell
python tools/build_kb_chunks.py kb/example-salon.md example
```

This writes `data/kb_chunks.jsonl`. Each chunk repeats the salon name and its
section, and every table row becomes its own chunk. Sections that only describe
the dataset are skipped, so a customer never reads "this came from 699
conversations".

`tools/load_kb.py`, which embeds the chunks and loads them, still writes the
pre-migration columns. It will fail against the new schema until it is updated
to set `embed_model` and to stop creating partial `tenants` rows.

---

## Rebuilding the analysis

The source chat export (a PDF) contains real customer data and is not
committed: `*.pdf` and `data/` are gitignored. With the PDF in the repo root:

```powershell
python tools/extract_pdf.py <chat-export>.pdf data/chats_raw.txt
python tools/parse_chats.py          # -> structured chat records
python tools/mine_kb.py              # prices, policies, agent phrasing
python tools/analyze_failures.py     # chats labelled Ideal=No vs Ideal=Yes
python tools/count_defects.py        # concrete defect counts
```

Other scripts: `analyze_chats.py` (traffic overview), `extract_style_prices.py`
(style-to-price mapping), `read_outcomes.py` (outcome notes by label), and
`validate_workflow.py` (checks exported n8n JSON for duplicate node names,
dangling connections and stale `$('Node')` references).

---

## What the data showed

- **699 chats, 9,490 messages, 3 salons**: 644 from Instagram, 55 from Facebook.
- **85% of traffic** is about price, booking, or hours and location, all of which
  can be automated.
- **260 appointments** were sent a "confirmed" card, but **only 5** show any
  deposit reply. That gap is the biggest revenue leak, and it is why the system
  separates `reserved` from `confirmed` and only staff can confirm.
- **183 confirmation cards** listed both addresses at once. Cards now show
  exactly one location.

Each of these becomes a zero-tolerance metric in FRD §1.3. Examples: no price
outside `services`, no "confirmed" wording without a verified deposit, no double
bookings, and no bot replies while a human has taken over.

---

## Adding a salon

The full onboarding checklist is in FRD §13.8. In short:

1. Write `kb/<salon>.md` in the same shape as `kb/example-salon.md`.
2. Insert the `tenants` row, at least one location and resource, and the
   `services` price list.
3. Build and load the KB chunks.
4. Activate the tenant. A tenant missing any go-live field (FRD §11.2) is
   refused.

No workflow changes.

---

## License

[MIT](LICENSE) © 2026 Shayan Ali

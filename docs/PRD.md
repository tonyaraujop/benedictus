# PRD — Benedictus

> A query bem-dita.

## 1. Overview

**Benedictus** is a Ruby gem providing a CLI for Rails developers to inspect and understand the execution plan of any ActiveRecord query — scopes, query objects, or any object that returns an `ActiveRecord::Relation`. The name comes from Latin *benedictus* ("well-spoken", "well-said"); the gem turns the obscure PostgreSQL `EXPLAIN` output into a clear, human-readable tree.

## 2. Problem

PostgreSQL's `EXPLAIN` and `EXPLAIN ANALYZE` outputs are notoriously hard to read:

- Indentation-based tree is fragile and unfamiliar.
- Numbers appear without context (cost in arbitrary units, time interleaved with rows).
- Critical issues — sequential scans on large tables, bad row estimates, sorts spilling to disk — are not visually highlighted.
- No actionable suggestions accompany the plan.
- Developers must mentally map their Ruby code (scopes, joins, query objects) back to SQL fragments before the plan makes sense.

External tools like [explain.dalibo.com](https://explain.dalibo.com) or pgMustard help, but require leaving the terminal, copying SQL by hand, and don't accept Ruby/Rails expressions as input.

## 3. Target Users

- **Primary**: Rails developers (junior to senior) using PostgreSQL who write queries via scopes, query objects, or other Ruby abstractions and want fast feedback on query performance.
- **Secondary**: DBAs and performance engineers reviewing Rails apps.

## 4. Goals (v1)

- Run from terminal: `bundle exec benedictus "User.active.recent"`
- Accept any Ruby expression that resolves to an `ActiveRecord::Relation`
- Accept query objects that respond to `.call` returning a Relation
- Render the plan as a colored tree in the terminal
- Highlight common performance issues with inline warnings
- Support both `EXPLAIN` (default) and `EXPLAIN ANALYZE` (via `--analyze`)
- Be safe by default — never accidentally execute mutating SQL

## 5. Non-Goals (v1)

- MySQL, SQLite, or any non-PostgreSQL database
- Web UI
- Comparing two plans (diff)
- N+1 detection across multiple queries
- Index suggestions backed by schema introspection
- Persistent history of analyses
- Running outside the project's `bundle exec` context

## 6. User Stories

- **US-1** — As a developer, I want to type `bundle exec benedictus "Order.recent_by_user(123)"` and see, in seconds, what database operations that scope triggers and where time is spent.
- **US-2** — As a developer, I want to add `--analyze` to see actual execution times, not just estimates.
- **US-3** — As a developer, I want immediate visual cues (red for slow ops, yellow for warnings) so I can spot issues without reading every number.
- **US-4** — As a developer, I want safety so I can run `--analyze` on any query without fear of mutating the database.
- **US-5** — As a developer, I want a short alias (`bnd` or `bemdito`) instead of typing `benedictus` every time.
- **US-6** — As a developer, I want to see the actual SQL being executed when I add `--sql`.
- **US-7** — As a developer, I want to dump the raw JSON plan (`--format=json`) so I can paste it into explain.dalibo.com for a deeper look.

## 7. Functional Requirements

### FR-1 — CLI Invocation

- Primary executable: `benedictus`
- Aliases registered as additional executables: `bnd`, `bemdito`
- Invoked via `bundle exec <executable> "<expression>" [options]`
- The Ruby expression is the first positional argument and must be a single quoted string

### FR-2 — Options

| Flag | Description | Default |
|------|-------------|---------|
| `--analyze` / `--analyse` | Run `EXPLAIN ANALYZE` instead of `EXPLAIN` | false |
| `--format FORMAT` | Output format: `tree`, `json`, `raw` | `tree` |
| `--sql` | Print the SQL being analyzed (formatted) | false |
| `--buffers` | Include buffer usage info (requires `--analyze`) | false |
| `--verbose` | Verbose plan output | false |
| `--no-color` | Disable colored output | false (color on if TTY) |
| `--help` / `-h` | Show help | — |
| `--version` / `-v` | Show version | — |

`NO_COLOR` environment variable must also disable color (per [no-color.org](https://no-color.org)).

### FR-3 — Input Resolution

The CLI must accept:

- ActiveRecord scope chains: `User.active.recent`
- Direct relation expressions: `User.where(active: true).order(:created_at)`
- Query objects responding to `.call`: `UsersQuery.new(active: true).call`
- Any object that, after the resolution chain, responds to `.to_sql`

If the expression evaluates to something that does not respond to `.to_sql` (after attempting `.call` if applicable), the CLI must error with a clear message indicating the actual class returned and what the gem expected.

### FR-4 — Safety Mechanisms (when `--analyze`)

Both of the following must be applied:

1. Wrap the EXPLAIN ANALYZE in a transaction with explicit rollback (`raise ActiveRecord::Rollback`).
2. Refuse to run if the resolved SQL does not start with `SELECT` (case-insensitive, after stripping leading whitespace and SQL comments). On refusal, exit with a non-zero code and a message like `--analyze can only be used with SELECT queries (got: UPDATE...)`.

The successful output must include a small footer: `Executed inside rolled-back transaction.`

### FR-5 — Tree Rendering (default `--format=tree`)

- Box-drawing characters for tree structure (`├─`, `│`, `└─`).
- Each node displays: node type, target relation (when applicable), cost, actual time (if analyzed), rows.
- Color coding:
  - **Red** — critical issues (Seq Scan on large table, large estimation error, external sort).
  - **Yellow** — warnings (moderate concerns).
  - **Green** — efficient operations (Index Scan / Index Only Scan).
  - **Default** — everything else.
- Inline warnings appear under the affected node, indented and prefixed with a glyph (e.g. `⚠`).
- Top-level summary block: total cost, total time (if analyzed), rows returned, planning time, execution time.

#### Sample output (target aesthetic)

```
Query: User.active.with_recent_orders
Total cost: 1834.21    Execution time: 412.3 ms    Rows: 1,204

└─ Hash Join  (cost=234.10..1834.21  actual=412.3ms  rows=1204)
   ├─ Hash Cond: (orders.user_id = users.id)
   │
   ├─ Seq Scan on orders  (cost=0.00..1500.00  actual=389.2ms  rows=120000)
   │  ⚠  Seq Scan on a table with ~120k rows — consider an index on `created_at`
   │  ⚠  Plan estimated 12,000 rows, actual was 120,000 (10x drift) —
   │     consider running `ANALYZE orders` to refresh statistics.
   │
   └─ Hash  (cost=234.10..234.10  actual=18.7ms  rows=1500)
      └─ Index Scan using index_users_on_active on users
         (cost=0.42..234.10  actual=18.5ms  rows=1500)

Executed inside rolled-back transaction.
```

### FR-6 — Heuristics (v1)

The renderer must apply at least these warnings:

- **H-1** — Seq Scan on a table with > 10,000 estimated rows.
- **H-2** — Plan rows vs actual rows differ by > 10x (suggest `ANALYZE <table>`).
- **H-3** — Sort node with `Sort Method: external merge` (suggest tuning `work_mem` or adding an index).
- **H-4** — Nested Loop with outer loops > 10,000.

Each warning carries a severity (`:info`, `:warning`, `:critical`), a stable code (e.g. `:seq_scan_on_large_table`), a one-line message, and an optional suggestion.

### FR-7 — Output Formats

- `tree` (default) — the human-readable rendering described in FR-5.
- `json` — the raw JSON returned by `EXPLAIN (FORMAT JSON)`, pretty-printed and suitable for paste into dalibo.
- `raw` — text-format EXPLAIN exactly as Postgres returns it.

## 8. Success Metrics

This is OSS, so metrics are informal:

- Time from `gem install benedictus` to first successful run: under 2 minutes.
- A developer unfamiliar with EXPLAIN can identify the slowest node in their query within 30 seconds of seeing the output.
- Zero data corruption events caused by the safety mechanisms (i.e., no reports of mutating queries having been executed).

## 9. Future Considerations (post-v1)

- MySQL support (different EXPLAIN format, different safety model).
- `--diff plan_a.json plan_b.json` for comparing two analyses.
- `--trace` mode showing every query triggered by the expression (covers query objects that fire multiple queries internally).
- Index suggestions backed by schema introspection.
- Web UI similar to `letter_opener`.
- Rails console plugin: `User.active.recent.benedictus`.
- Save and load plans from disk for later inspection.

## 10. Naming & Branding

- **Gem name**: `benedictus`
- **CLI executables**: `benedictus`, `bnd`, `bemdito`
- **Tagline**: *A query bem-dita.*
- **Etymology**: Latin *benedictus* = *bene* (well) + *dictus* (said) = "well-said".

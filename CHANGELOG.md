# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.2.0] - 2026-05-11

### Changed

- **Dropped `pastel` and `anbt-sql-formatter` runtime dependencies.**
  Both gems are effectively unmaintained. Their roles are now filled by
  small internal modules:
  - `Benedictus::Color` — ~50-line ANSI wrapper with the same API
    surface we used (`red`/`yellow`/`green`/`cyan`/`bold`/`dim`/`italic`
    plus chained calls like `color.red.bold(text)`) and the same
    `enabled:` toggle.
  - `Benedictus::SqlFormatter` — tokenizer-light SQL pretty-printer for
    `--sql`. Strips string literals, dollar-quoted strings, line
    comments, and nested block comments before doing any keyword work,
    so embedded text like `WHERE bio = 'I will DELETE you'` is never
    mistaken for a clause.

  The only remaining runtime dependency is `thor`. No public CLI flags
  or output formats changed.

### Added

- **Fifth heuristic: `ExpensivePerRowScan`** — flags scan nodes whose
  per-row cost (`(total_cost − startup_cost) / plan_rows`) exceeds
  `1.0`, the most common indicator that correlated subplans (or
  expensive filter functions) are multiplying the work the scan does
  for every outer row. Severity is `:critical` (red) when the scan has
  subplan children, `:warning` (yellow) otherwise. Catches the
  "small Seq Scan with huge total cost" pattern that the row-count
  heuristic alone can't see.
- **Configurable heuristic thresholds via CLI flags**:
  - `--seq-scan-threshold ROWS` (default `10_000`)
  - `--drift-factor X` (default `10`)
  - `--nested-loop-threshold LOOPS` (default `10_000`)
  - `--per-row-cost-threshold COST` (default `1.0`)

  Heuristic constructors now accept a `threshold:` kwarg, and
  `Heuristics::Registry.new(config:)` routes named thresholds to the
  matching heuristic via each class's `.config_key`. Existing defaults
  unchanged.

## [0.1.0] - 2026-05-08

### Added — initial release

- **CLI** — `benedictus`, `bnd`, `bemdito` executables (Thor-backed).
  Positional Ruby expression dispatched to the `explain` task by
  default; `--version`/`-v` and `help` work without booting Rails.
- **Rails integration** — locates and loads the host application's
  `config/environment.rb`, evaluates the expression in `TOPLEVEL_BINDING`,
  resolves to an `ActiveRecord::Relation` (with `.call` / `.to_relation`
  / `.to_sql` fallbacks).
- **Plan parser** — typed in-memory tree of `Plan::Node`s built from
  Postgres' `EXPLAIN (FORMAT JSON)` envelope. Defensive against unknown
  or non-array `Plans` keys (preserved under `attrs`); empty-array
  envelopes raise a clear `DatabaseError`.
- **Tree renderer** — colored, indented box-drawing output with
  inline warnings, severity-aware coloring (critical red, warning
  yellow, info cyan, Index Scan / Index Only Scan green), Pastel
  with NO_COLOR/TTY honoring. `format_rows` preserves negative signs
  and truncates floats.
- **JSON renderer** — pretty-printed Postgres plan, paste-ready for
  explain.dalibo.com.
- **Raw renderer** — verbatim text-format EXPLAIN.
- **Heuristics** — four annotations: Seq Scan on large tables, row
  estimate drift (suggests `ANALYZE`), external sort, Nested Loop
  blowup. `Heuristics::Base#apply` raises `NotImplementedError` if a
  subclass forgets to override.
- **Safety (`--analyze` only)**:
  - SELECT-only static check that **first normalizes** the SQL —
    strips single-quoted *and* dollar-quoted strings, line comments,
    and *nested* block comments — before scanning the first keyword
    or detecting data-modifying CTEs. Eliminates false positives like
    `WHERE bio = 'I will DELETE you'` and false negatives that hide
    DML behind comments.
  - **Multi-statement rejection**: SQL containing `;` outside string
    literals is refused. `"SELECT 1; DELETE FROM users"` no longer
    passes through to the adapter.
  - **`RawSqlAdapter` rejection under `--analyze`**: only actual
    `ActiveRecord::Relation` instances are accepted; arbitrary objects
    responding to `.to_sql` are refused with a clear error.
  - **Stricter rollback wrapper**: `klass <= ActiveRecord::Base` is
    enforced. A duck-typed `.transaction` that doesn't actually open a
    DB transaction can no longer silently disable the rollback.
  - Footer wording calls out that volatile-function side effects
    (`setval`, `pg_advisory_lock`, `pg_notify`, `dblink`, …) are NOT
    reverted by ROLLBACK. README documents the full list.
- **Error→exit-code mapping** — RailsNotFound (2), Evaluation /
  Unresolvable (3), UnsafeQuery (4), Database (5).
- **CLI dispatch hardening**: `--analyze` and other Thor flags route
  to the right command; expressions starting with `-` (e.g.
  `-1.times`, `-User.count`) are correctly treated as expressions
  rather than flags.
- **`--buffers` without `--analyze`**: emits a stderr warning per
  ERD §5.5 instead of being silently dropped.

### Configuration

- `BENEDICTUS_RAILS_ENV` overrides `RAILS_ENV` for the CLI invocation.
- `NO_COLOR` and `--no-color` both disable color.

### Known limitations (deferred)

- Terminal-width-aware truncation for very wide rows (PRD §11 Q3) is
  not implemented; deep/wide trees may wrap awkwardly on narrow
  terminals.
- The four heuristics are the v1 set; more (N+1 detection, index
  suggestions backed by schema introspection, plan diffing) are
  marked post-v1 in PRD §9.
- Only Rails 8.x is exercised by CI; 6.1 / 7.x compatibility is
  asserted by API surface but not by automated tests.

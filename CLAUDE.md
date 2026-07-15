# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Overview

Benedictus is a Ruby gem providing a CLI for Rails developers to inspect database EXPLAIN plans. It supports **PostgreSQL, MySQL, and SQLite**. The gem takes Ruby expressions that resolve to `ActiveRecord::Relation` objects, runs EXPLAIN (or EXPLAIN ANALYZE), parses the plan, applies heuristics to detect performance issues, and renders a colored tree in the terminal.

The gem is intentionally minimal: no daemon, no persistent state, no IPC. Each invocation boots Rails, evaluates the expression, runs the query plan, and exits.

**Multi-Database Support:** The gem uses the Strategy Pattern with database adapters to handle different EXPLAIN formats. PostgreSQL provides full support with all features; MySQL and SQLite have graceful degradation with limited capabilities.

## Commands

### Development
```sh
# Install dependencies
bundle install

# Run unit tests (no database required)
bundle exec rspec spec/benedictus
# or: bundle exec rake spec

# Run integration tests (requires database - default PostgreSQL)
bundle exec rspec spec/integration
# or: bundle exec rake integration

# Run integration tests with specific adapter
BENEDICTUS_DB_ADAPTER=mysql2 bundle exec rspec spec/integration
BENEDICTUS_DB_ADAPTER=sqlite3 bundle exec rspec spec/integration

# Lint
bundle exec rubocop
# or: bundle exec rake rubocop

# Run default task (unit tests + rubocop)
bundle exec rake
```

### Integration Test Setup
Integration tests support multiple databases. Use `BENEDICTUS_DB_ADAPTER` to switch:

**PostgreSQL** (default):
```sh
docker run -d --name benedictus-pg -p 5432:5432 \
  -e POSTGRES_PASSWORD=postgres \
  postgres:16
```
Override via: `BENEDICTUS_PG_HOST`, `BENEDICTUS_PG_PORT`, `BENEDICTUS_PG_USER`, `BENEDICTUS_PG_PASSWORD`, `BENEDICTUS_PG_DB`.

**MySQL**:
```sh
docker run -d --name benedictus-mysql -p 3306:3306 \
  -e MYSQL_ALLOW_EMPTY_PASSWORD=yes \
  mysql:8.0
BENEDICTUS_DB_ADAPTER=mysql2 bundle exec rspec spec/integration
```
Override via: `BENEDICTUS_MYSQL_HOST`, `BENEDICTUS_MYSQL_PORT`, `BENEDICTUS_MYSQL_USER`, `BENEDICTUS_MYSQL_PASSWORD`, `BENEDICTUS_MYSQL_DB`.

**SQLite**:
```sh
BENEDICTUS_DB_ADAPTER=sqlite3 bundle exec rspec spec/integration
```
Override via: `BENEDICTUS_SQLITE_DB`.

### Using the Gem
```sh
# From a Rails app with benedictus in Gemfile
bundle exec benedictus "User.active.recent"
bundle exec benedictus "User.where(active: true)" --analyze
bundle exec bnd "Order.recent" --sql --format=tree
```

## Architecture

The pipeline is strictly linear with database adapter strategy:

```
CLI args → Boot Rails → Eval expression → Resolve to Relation → Extract SQL
  → Detect database adapter (Factory)
  → Safety check (if --analyze) → Adapter: Run EXPLAIN
  → Adapter: Parse output → Adapter: Normalize nodes
  → Parse tree → Filter & apply heuristics (by adapter capability)
  → Render (tree|json|raw)
```

### Key Components

- **`Benedictus::CLI`** (Thor) — entry point, option parsing, error-to-exit-code mapping
- **`Benedictus::Runner`** — orchestrates the full pipeline, passes adapter through chain
- **`Benedictus::RailsLoader`** — boots `config/environment.rb` from CWD upward
- **`Benedictus::ExpressionEvaluator`** — evaluates user string via `eval(expression, TOPLEVEL_BINDING)`. Security: this is intentional for a dev-only tool; the expression is the developer's own Ruby code. Never pass untrusted input.
- **`Benedictus::RelationResolver`** — resolves the eval result to an `ActiveRecord::Relation`. Resolution order: `Relation` → `.call` → `.to_relation` → `.to_sql` (wrapped) → error.
- **`Benedictus::Adapters::Factory`** — detects database from `connection.adapter_name`, returns appropriate adapter instance (PostgresqlAdapter, MysqlAdapter, or SqliteAdapter). Maps variants: postgis→postgresql, mysql2/trilogy→mysql, sqlite3→sqlite.
- **`Benedictus::Adapters::Base`** — abstract interface with 5 methods: `execute_explain`, `parse_explain`, `normalize_node`, `capabilities`, `supported_heuristics`.
- **`Benedictus::Adapters::PostgresqlAdapter`** — full PostgreSQL support. Uses `EXPLAIN (FORMAT JSON)` with ANALYZE/BUFFERS/VERBOSE options. Pass-through normalization (already canonical). Supports all 5 heuristics.
- **`Benedictus::Adapters::MysqlAdapter`** — MySQL support. Transforms MySQL's `query_block` JSON structure to PostgreSQL-like `Plan` structure. Maps `access_type` to node types. Supports 2 heuristics (SeqScanOnLargeTable, RowEstimateDrift).
- **`Benedictus::Adapters::SqliteAdapter`** — SQLite support. Parses text-based `EXPLAIN QUERY PLAN` output. Reconstructs tree from id/parent relationships. Supports 1 heuristic (SeqScanOnLargeTable basic).
- **`Benedictus::SafetyGuard`** — when `--analyze`, ensures SQL starts with `SELECT` (after stripping comments/whitespace) and wraps execution in `relation.klass.transaction { ... raise ActiveRecord::Rollback }`. The transaction **always** rolls back for PostgreSQL, but volatile Postgres functions (setval, pg_advisory_lock, pg_notify, dblink) escape rollback. **MySQL ANALYZE is disabled by default** as it cannot be rolled back.
- **`Benedictus::PlanRunner`** — creates adapter via Factory, delegates EXPLAIN execution to adapter. Uses the Relation's connection, which respects Rails multi-DB role/shard bindings.
- **`Benedictus::Plan::Parser`** — transforms adapter output into a typed tree of `Plan::Node` instances. Calls `adapter.normalize_node` for each node during tree building.
- **`Benedictus::Heuristics::Registry`** — walks the tree, filters heuristics by `adapter.supported_heuristics`, applies each registered heuristic, annotates nodes with `Warning` objects.
- **Renderers** — `TreeRenderer` (colored terminal tree), `JsonRenderer` (pretty-printed JSON), `RawRenderer` (re-runs EXPLAIN with TEXT format).

### Directory Structure

```
lib/benedictus/
├── cli.rb, runner.rb, version.rb, errors.rb
├── rails_loader.rb, expression_evaluator.rb, relation_resolver.rb
├── safety_guard.rb, plan_runner.rb
├── color.rb, sql_formatter.rb           # internal, no external deps
├── adapters/{base.rb, factory.rb, postgresql_adapter.rb, mysql_adapter.rb, sqlite_adapter.rb}
├── plan/{parser.rb, node.rb, tree.rb}
├── heuristics/{base.rb, registry.rb, warning.rb, seq_scan_on_large_table.rb, ...}
└── renderers/{tree_renderer.rb, json_renderer.rb, raw_renderer.rb}

exe/                                      # three identical executables
spec/benedictus/                          # unit tests (no DB)
spec/benedictus/adapters/                 # adapter unit tests
spec/integration/                         # full pipeline (needs DB)
spec/fixtures/plans/                      # canned EXPLAIN outputs
├── *.json                                # PostgreSQL JSON plans
├── mysql/*.json                          # MySQL JSON plans
└── sqlite/*.txt                          # SQLite text plans
spec/support/dummy_app/                   # minimal Rails app for integration
```

## Testing Approach

- **Unit tests** (`spec/benedictus/**/*_spec.rb`) — pure logic, no Rails, no DB. Test parsers against fixtures, heuristics against synthetic nodes, renderers with `--no-color` snapshots, adapters with mocked connections.
- **Integration tests** (`spec/integration/**/*_spec.rb`) — full end-to-end via subprocess (`Open3.capture3`), using the dummy Rails app. Skipped if database unreachable. Parameterizable by adapter via `BENEDICTUS_DB_ADAPTER`.
- Run unit suite: `bundle exec rake spec`
- Run integration suite: `bundle exec rake integration`

## Important Conventions

- **Safety first** — `--analyze` must always wrap in a rolled-back transaction (PostgreSQL only) and reject non-SELECT queries. The `SafetyGuard` tokenizer strips string literals (single-quoted and dollar-quoted), line comments, and block comments before keyword scanning. **MySQL ANALYZE is disabled by default** as it cannot be rolled back (will require `--force-analyze` flag in Phase 7).
- **Database access** — always use `relation.klass.connection`, not `ActiveRecord::Base.connection`, to respect multi-DB setups.
- **Adapter pattern** — database-specific logic is isolated in adapters. Each adapter implements 5 methods: `execute_explain`, `parse_explain`, `normalize_node`, `capabilities`, `supported_heuristics`. Factory auto-detects adapter from connection.
- **Graceful degradation** — databases with fewer capabilities (MySQL, SQLite) get filtered heuristics. Registry checks `adapter.supported_heuristics` before applying.
- **Node normalization** — each adapter normalizes its output to PostgreSQL-like structure. MySQL transforms `query_block` → `Plan`; SQLite transforms text → nodes with tree reconstruction.
- **Error handling** — custom error hierarchy in `lib/benedictus/errors.rb` with distinct exit codes. Top-level CLI rescue prints to stderr (red when color enabled) and exits with appropriate code. Added `UnsupportedDatabaseError` for unknown adapters.
- **No external dependencies** — runtime deps are minimal: `thor` only. No activesupport, no rails, no pg/mysql2/sqlite3 in gemspec (host app provides). `Benedictus::Color` and `Benedictus::SqlFormatter` are internal implementations.
- **Eval is intentional** — the gem uses `eval` by design for evaluating user expressions. This is documented in README as acceptable for a dev-only tool. `Security/Eval` cop is disabled for `expression_evaluator.rb`.
- **Heuristic thresholds** — all heuristic triggers are overridable via CLI flags (`--seq-scan-threshold`, `--drift-factor`, etc.). Defaults tuned for common cases.

## Code Style

- RuboCop enforced via CI and `bundle exec rake` default task
- Max line length: 120
- Double-quoted strings throughout
- No trailing commas in multi-line literals
- Method length: 35 (parsers/heuristics are naturally longer)
- Top-level class documentation disabled (README is the doc surface)

## Branch Support

This gem targets:
- Ruby >= 3.1
- ActiveRecord >= 6.1 (Rails 6.1, 7.x, 8.x)
- PostgreSQL (any version supported by target Rails) - full support
- MySQL >= 5.7 (JSON EXPLAIN support) - partial support, 2 heuristics
- SQLite >= 3.8 (EXPLAIN QUERY PLAN support) - basic support, 1 heuristic

CI verifies against multiple Ruby/Rails/database combinations.

# ERD — Benedictus

Engineering requirements for the `benedictus` gem. This document complements the PRD; it focuses on architecture, technical decisions, and the implementation order.

## 1. Architecture Overview

Benedictus is a single-process command-line tool. The pipeline is linear:

```
[CLI args]
   ↓
[Boot Rails app — config/environment.rb]
   ↓
[Evaluate the user expression in Rails context]
   ↓
[Resolve to ActiveRecord::Relation]
   ↓
[Extract SQL via .to_sql]
   ↓
[Safety check (only when --analyze)]
   ↓
[Run EXPLAIN (FORMAT JSON) via the Relation's connection]
   ↓
[Parse JSON plan into a typed in-memory tree]
   ↓
[Apply heuristics → annotate tree with warnings]
   ↓
[Render to terminal (tree | json | raw)]
```

There is no daemon, no persistent state, no IPC. Each invocation boots Rails, does its work, and exits.

## 2. Tech Stack

- **Language**: Ruby >= 3.1 (matches the Rails 7+ floor).
- **Target Rails**: >= 6.1 (multi-DB support landed there).
- **Database**: PostgreSQL (any version supported by the targeted Rails versions).
- **CLI framework**: [Thor](https://github.com/rails/thor) — idiomatic in Rails ecosystem, handles option parsing and help generation.
- **Color output**: `Benedictus::Color` — small internal ANSI wrapper (no external dep). Respects `NO_COLOR`, easy to disable for tests. Replaced the unmaintained `pastel` gem.
- **SQL formatting** (for `--sql`): `Benedictus::SqlFormatter` — internal tokenizer-light formatter (no external dep). Replaced the unmaintained `anbt-sql-formatter` gem.

Runtime dependencies must stay minimal. No `activesupport`, no `rails`, no DB drivers in the gemspec — those come from the host application.

## 3. Project Structure

```
benedictus/
├── benedictus.gemspec
├── Gemfile
├── README.md
├── LICENSE
├── CHANGELOG.md
├── exe/
│   ├── benedictus              # primary executable
│   ├── bnd                     # alias
│   └── bemdito                 # alias
├── lib/
│   ├── benedictus.rb           # entry point, autoload wiring
│   └── benedictus/
│       ├── version.rb
│       ├── cli.rb              # Thor::CLI subclass
│       ├── runner.rb           # orchestrates the pipeline
│       ├── rails_loader.rb     # boots config/environment.rb
│       ├── expression_evaluator.rb
│       ├── relation_resolver.rb
│       ├── safety_guard.rb
│       ├── plan_runner.rb
│       ├── plan/
│       │   ├── parser.rb       # JSON → typed tree
│       │   ├── node.rb
│       │   └── tree.rb
│       ├── heuristics/
│       │   ├── base.rb
│       │   ├── seq_scan_on_large_table.rb
│       │   ├── row_estimate_drift.rb
│       │   ├── external_sort.rb
│       │   ├── nested_loop_blowup.rb
│       │   └── registry.rb
│       ├── renderers/
│       │   ├── tree_renderer.rb
│       │   ├── json_renderer.rb
│       │   └── raw_renderer.rb
│       └── errors.rb
└── spec/
    ├── spec_helper.rb
    ├── benedictus/
    │   ├── plan/
    │   ├── heuristics/
    │   └── renderers/
    ├── integration/
    │   └── cli_spec.rb         # uses dummy Rails app
    ├── fixtures/
    │   └── plans/              # canned EXPLAIN JSON outputs
    └── support/
        └── dummy_app/          # tiny Rails app for integration tests
```

## 4. CLI Design (Thor)

```ruby
module Benedictus
  class CLI < Thor
    default_task :explain
    map %w[--version -v] => :version

    desc "explain EXPRESSION", "Explain the given Ruby expression's query"
    option :analyze, type: :boolean, default: false, aliases: %w[--analyse]
    option :format,  type: :string,  default: "tree", enum: %w[tree json raw]
    option :sql,     type: :boolean, default: false
    option :buffers, type: :boolean, default: false
    option :verbose, type: :boolean, default: false
    option :"no-color", type: :boolean, default: false
    def explain(expression)
      Runner.new(expression: expression, options: options).call
    end

    desc "version", "Print version"
    def version
      puts Benedictus::VERSION
    end
  end
end
```

The three executables (`benedictus`, `bnd`, `bemdito`) are identical files, each calling `Benedictus::CLI.start(ARGV)`.

## 5. Core Components

### 5.1 RailsLoader

Locates and loads the Rails environment.

- Searches for `config/environment.rb` from the current working directory upward (parent traversal).
- `require File.expand_path("config/environment", root)`.
- Honors `BENEDICTUS_RAILS_ENV` env var to override `RAILS_ENV` (defaults to `development`).
- Raises `Benedictus::RailsNotFoundError` with a clear message if not in a Rails app.

### 5.2 ExpressionEvaluator

Evaluates the user's string expression and returns whatever it resolves to.

- Uses `eval(expression, TOPLEVEL_BINDING)` so models load without prefix.
- Catches `NameError`, `NoMethodError`, `SyntaxError`, `LoadError` → wraps them in `Benedictus::EvaluationError` with the original message and a hint.
- Does **not** sanitize input. This is a development tool; the developer wrote the expression themselves. This must be documented loudly in the README.

### 5.3 RelationResolver

Takes whatever the evaluator returned and produces an `ActiveRecord::Relation`.

Resolution order:

1. If `ActiveRecord::Relation` → return as-is.
2. Else if responds to `:call` → invoke and recurse on the result.
3. Else if responds to `:to_relation` → invoke and use that.
4. Else if responds to `:to_sql` → wrap in a thin `RawSql` adapter exposing `to_sql` and `klass = ActiveRecord::Base`.
5. Else → raise `Benedictus::UnresolvableExpression` with the actual class name in the message.

Recursion in step 2 must guard against infinite loops (max depth = 5).

### 5.4 SafetyGuard

Two responsibilities, applied only when `--analyze` is set:

1. **Static check** — strip leading whitespace and SQL comments from the SQL, verify the first keyword is `SELECT` (case-insensitive). On failure, raise `Benedictus::UnsafeQueryError` with the offending opening keyword.
2. **Dynamic guard** — wrap execution in `relation.klass.transaction(requires_new: true) { ... ; raise ActiveRecord::Rollback }`. The transaction must always rollback, even on success.

### 5.5 PlanRunner

Executes EXPLAIN against the database connection.

- Builds the EXPLAIN options string from CLI flags:
  - `--analyze` → adds `ANALYZE`
  - `--buffers` → adds `BUFFERS` (only valid when analyzing; warn otherwise)
  - `--verbose` → adds `VERBOSE`
  - Always: `FORMAT JSON`
- Uses the resolved Relation's connection: `relation.klass.connection.exec_query(...)`. This automatically respects multi-DB role/shard switching.
- Postgres returns the JSON plan as a single-row, single-column result whose value is a JSON-encoded string. Parse with `JSON.parse`.
- Returns the parsed structure (always an `Array` with a single `Hash` at index 0).

### 5.6 Plan::Parser, Plan::Node, Plan::Tree

`Plan::Parser` transforms the raw Postgres JSON into a typed in-memory tree of `Plan::Node` instances.

`Plan::Node` is a value object exposing:

- `node_type` (e.g., `"Seq Scan"`, `"Index Scan"`, `"Nested Loop"`)
- `relation_name` (when applicable)
- `total_cost`, `startup_cost`
- `plan_rows`, `actual_rows`
- `actual_total_time`, `actual_loops`
- `filter`, `index_cond`, `join_filter`, `sort_method`, `sort_key`
- `children` — array of `Plan::Node`
- `warnings` — array of `Warning` populated by heuristics
- `attrs` — raw hash for less-common fields

`Plan::Tree` wraps the root node and exposes:

- `total_cost`, `total_time` (sum or root-level metrics)
- `each_node(&block)` (depth-first traversal)
- `planning_time`, `execution_time` (top-level Postgres fields)

### 5.7 Heuristics

Each heuristic is a class inheriting from `Heuristics::Base`, implementing `apply(node) -> Array<Warning>`.

`Heuristics::Registry` holds the registered classes. `Runner` walks the tree once with `tree.each_node` and dispatches each node to every registered heuristic, collecting warnings into the node.

`Warning` value object:

- `severity` — `:info`, `:warning`, `:critical`
- `code` — e.g. `:seq_scan_on_large_table`
- `message` — one-line human description
- `suggestion` — optional, e.g. `Add an index on users.active`

#### v1 Heuristics

- **`SeqScanOnLargeTable`** — `node_type == "Seq Scan"` and `plan_rows > 10_000`. Severity: `:critical`.
- **`RowEstimateDrift`** — `actual_rows > 0` and `actual_rows / [plan_rows, 1].max > 10` (or vice versa). Severity: `:warning`. Suggestion: `ANALYZE <relation_name>`.
- **`ExternalSort`** — `node_type == "Sort"` and `attrs["Sort Method"]` includes `"external"`. Severity: `:critical`.
- **`NestedLoopBlowup`** — `node_type == "Nested Loop"` and `actual_loops > 10_000`. Severity: `:warning`.

### 5.8 Renderers

Three renderers, selected by `--format`:

- **`TreeRenderer`** — the showcase output. Uses `Benedictus::Color` for ANSI styling, box-drawing chars (`├─`, `│`, `└─`), and stacks warnings under each node. Detects terminal width via `IO.console.winsize` and trims long fields. Disables color when `--no-color`, `NO_COLOR`, or `!STDOUT.tty?`.
- **`JsonRenderer`** — pretty-prints the raw Postgres JSON via `JSON.pretty_generate`.
- **`RawRenderer`** — re-runs EXPLAIN with `FORMAT TEXT` and prints verbatim. (Yes, this is a second EXPLAIN call; that's acceptable.)

## 6. Database Interaction

All DB access goes through the connection associated with the resolved Relation's model:

```ruby
relation.klass.connection.exec_query(sql)
```

This is preferred over `ActiveRecord::Base.connection` because Rails 6+ multi-DB setups bind connections per-model (and per-role), and using the Relation's klass picks the right one automatically.

The transaction for `--analyze` is opened on the same model:

```ruby
relation.klass.transaction(requires_new: true) do
  result = run_explain
  raise ActiveRecord::Rollback
end
```

## 7. Error Handling

Custom error hierarchy in `lib/benedictus/errors.rb`:

```
Benedictus::Error                       # base
├── Benedictus::RailsNotFoundError      # not in a Rails app
├── Benedictus::EvaluationError         # expression failed to eval
├── Benedictus::UnresolvableExpression  # didn't resolve to a Relation
├── Benedictus::UnsafeQueryError        # --analyze on non-SELECT
└── Benedictus::DatabaseError           # connection / EXPLAIN failure
```

Exit codes:

- `0` — success
- `1` — generic error
- `2` — `RailsNotFoundError`
- `3` — `EvaluationError` / `UnresolvableExpression`
- `4` — `UnsafeQueryError`
- `5` — `DatabaseError`

The CLI's top-level rescue prints the error message to stderr (in red, when color is enabled) and exits with the corresponding code.

## 8. Testing Strategy

### Unit tests (RSpec)

- `Plan::Parser` against a library of canned Postgres JSON outputs in `spec/fixtures/plans/` (cover Seq Scan, Index Scan, Hash Join, Nested Loop, Sort, Aggregate, CTE, Subquery, Bitmap Heap Scan).
- Each `Heuristic` against synthetic `Plan::Node` instances.
- Each `Renderer` snapshot-tested against known plans (use `--no-color` for snapshots).
- `SafetyGuard` against a list of known-mutating SQL strings (UPDATE, DELETE, INSERT, TRUNCATE, ALTER, DROP, with leading whitespace and comments).

### Integration tests

- A minimal dummy Rails app under `spec/support/dummy_app/` with two or three models and seeded data.
- For full PostgreSQL tests in CI: a Postgres service (Docker or GitHub Actions service container).
- Run the actual CLI binary as a subprocess (`Open3.capture3`) and assert on stdout/stderr/exit code.

### Manual / acceptance

- README ships with a demo Rails app and a sample run.
- A `bin/console` for poking at internal classes interactively.

## 9. Distribution

`benedictus.gemspec`:

```ruby
spec.executables    = %w[benedictus bnd bemdito]
spec.required_ruby_version = ">= 3.1"

spec.add_dependency "thor",   "~> 1.0"

spec.add_development_dependency "rspec",   "~> 3.13"
spec.add_development_dependency "rails",   ">= 6.1"
spec.add_development_dependency "pg",      "~> 1.5"
spec.add_development_dependency "sqlite3"
spec.add_development_dependency "rubocop"
```

Distribution targets:

- RubyGems.org for the gem itself.
- GitHub releases tagged at each version.
- README badges: gem version, build status, license.

## 10. Initial Implementation Plan

Suggested order for the first build pass. Each step is independently testable.

1. **Skeleton** — `bundle gem benedictus`. Configure gemspec, dependencies, and the three executables under `exe/`. Verify `bundle exec benedictus --version` prints the version.
2. **Plan parser** — implement `Plan::Parser`, `Plan::Node`, `Plan::Tree` against fixtures of canned Postgres JSON. No DB or Rails involved yet — pure data transformation. Full unit coverage.
3. **Tree renderer (plain)** — render the parsed tree as monochrome plain text. Snapshot tests against fixtures.
4. **Tree renderer (styled)** — layer ANSI styling (`Benedictus::Color`) and box-drawing chars. Honor `--no-color`, `NO_COLOR`, and TTY detection.
5. **Heuristics** — implement the four v1 heuristics, each as its own class with unit tests. Wire `Heuristics::Registry` and integrate into the renderer.
6. **Rails loader, evaluator, resolver** — get from a string expression to a SQL string end-to-end, using the dummy Rails app under `spec/support/dummy_app/`.
7. **PlanRunner + SafetyGuard** — actually run EXPLAIN against the dummy DB. Add the SELECT-only check and the rolled-back transaction.
8. **CLI wiring** — Thor command, executables, ARGV plumbing, error-to-exit-code mapping.
9. **JSON and raw renderers** — quick wins after the tree renderer is solid.
10. **Polish** — error messages, `--help`, README with examples, CHANGELOG entry.
11. **Release v0.1.0** to RubyGems.

## 11. Open Questions and Risks

- **Q1** — Should we support reading the expression from STDIN or a file? Defer to v2.
- **Q2** — How to handle queries with bind parameters? `.to_sql` interpolates them; verify behavior across AR 6.1, 7.0, 7.1, 7.2.
- **Q3** — For very wide trees, terminal wrapping breaks box-drawing. Mitigation: detect width, truncate cell contents, document a `--no-trim` escape hatch.
- **Q4** — Some Rails apps boot slowly. Spring-style preloader could help in v2.
- **R1** — `eval` of arbitrary expressions is unsafe in principle. Acceptable here because the tool is dev-only and the developer wrote the expression themselves. Document loudly.
- **R2** — PostgreSQL's JSON plan format has changed slightly between major versions. Code defensively against missing keys; never raise on unexpected attributes — fall back to displaying them under `attrs`.
- **R3** — ANSI color output may not match every terminal. Always provide a clean monochrome path tested in CI (`NO_COLOR`, `--no-color`, and non-TTY all force plain text).

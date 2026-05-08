# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added — initial v1

- **CLI** — `benedictus`, `bnd`, `bemdito` executables (Thor-backed).
  Positional Ruby expression dispatched to the `explain` task by
  default; `--version`/`-v` and `help` work without booting Rails.
- **Rails integration** — locates and loads the host application's
  `config/environment.rb`, evaluates the expression in `TOPLEVEL_BINDING`,
  resolves to an `ActiveRecord::Relation` (with `.call` / `.to_relation`
  / `.to_sql` fallbacks).
- **Plan parser** — typed in-memory tree of `Plan::Node`s built from
  Postgres' `EXPLAIN (FORMAT JSON)` envelope, defensive against
  unknown keys (preserved under `attrs`).
- **Tree renderer** — colored, indented box-drawing output with
  inline warnings, severity-aware coloring (critical red, warning
  yellow, info cyan, Index Scan / Index Only Scan green), Pastel
  with NO_COLOR/TTY honoring.
- **JSON renderer** — pretty-printed Postgres plan, paste-ready for
  explain.dalibo.com.
- **Raw renderer** — verbatim text-format EXPLAIN.
- **Heuristics** — four annotations: Seq Scan on large tables, row
  estimate drift (suggests ANALYZE), external sort, Nested Loop
  blowup. Each carries a stable code, severity, message, and
  optional suggestion.
- **Safety** — `--analyze` is gated by a SELECT-only static check
  (strips leading whitespace and SQL comments before inspecting the
  first keyword) and runs inside a rolled-back transaction.
- **Error→exit-code mapping** — RailsNotFound (2), Evaluation /
  Unresolvable (3), UnsafeQuery (4), Database (5).

### Configuration

- `BENEDICTUS_RAILS_ENV` overrides `RAILS_ENV` for the CLI invocation.
- `NO_COLOR` and `--no-color` both disable color.

# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- Initial v1 implementation: CLI, Plan parser, Tree/JSON/Raw renderers,
  four heuristics (Seq Scan on large table, row estimate drift, external
  sort, nested loop blowup), Rails loader, expression evaluator, relation
  resolver, safety guard, plan runner.
- Three executables: `benedictus`, `bnd`, `bemdito`.
- `--analyze` runs inside a rolled-back transaction, refuses non-SELECT SQL.

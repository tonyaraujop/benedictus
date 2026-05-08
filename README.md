# Benedictus

> A query bem-dita.

A Ruby gem that turns the obscure PostgreSQL `EXPLAIN` output into a
clear, colored, human-readable tree — for any ActiveRecord scope, query
object, or expression that resolves to an `ActiveRecord::Relation`.

```sh
bundle exec benedictus "User.active.with_recent_orders" --analyze
```

```
Query: User.active.with_recent_orders
Total cost: 1834.21    Execution time: 412.9 ms    Rows: 1,204

└─ Hash Join (cost=234.10..1834.21  actual=412.3 ms  rows=1,204)
   Hash Cond: (orders.user_id = users.id)
   ├─ Seq Scan on orders (cost=0.00..1500.00  actual=389.2 ms  rows=120,000)
   │  ⚠  Seq Scan on a table with ~12000 estimated rows
   │     Consider adding an index that matches the filter on `orders`.
   │  ⚠  Plan estimated 12000 rows, actual was 120000 (10.0x drift).
   │     Run `ANALYZE orders` to refresh planner statistics.
   └─ Hash (cost=234.10..234.10  actual=18.70 ms  rows=1,500)
      └─ Index Scan using index_users_on_active on users (cost=0.42..234.10  actual=18.50 ms  rows=1,500)
         Index Cond: (active = true)

Executed inside rolled-back transaction.
```

## Why?

PostgreSQL `EXPLAIN` is powerful but hard to read at a glance:

- The indentation-based tree is fragile and unfamiliar.
- Costs and times are interleaved with rows in a wall of text.
- Critical issues — sequential scans on large tables, bad row
  estimates, sorts spilling to disk — aren't visually highlighted.
- You have to mentally translate a Ruby scope chain back to SQL
  before the plan even starts to make sense.

Benedictus reads the plan, applies a small set of heuristics, and
renders it the way you'd actually want to read it.

## Installation

In your application's Gemfile, in the `:development` group:

```ruby
group :development do
  gem "benedictus"
end
```

Then:

```sh
bundle install
```

Three executables are installed: `benedictus`, `bnd`, `bemdito`.
They are interchangeable.

### Requirements

- Ruby >= 3.1
- Rails >= 6.1
- PostgreSQL (any version supported by your Rails app)

## Usage

The first positional argument is a Ruby expression that resolves to an
`ActiveRecord::Relation` — or a query object responding to `.call`, or
anything responding to `.to_sql`.

```sh
bundle exec benedictus "User.active.recent"
bundle exec benedictus "User.where(active: true).order(:created_at)"
bundle exec benedictus "OrdersQuery.new(user_id: 123).call"
bundle exec bnd        "User.active" --analyze --sql
```

### Options

| Flag                  | Description                                         | Default     |
|-----------------------|-----------------------------------------------------|-------------|
| `--analyze` / `--analyse` | Run `EXPLAIN ANALYZE` inside a rolled-back transaction | `false` |
| `--format FORMAT`     | Output format: `tree`, `json`, or `raw`             | `tree`      |
| `--sql`               | Print the SQL being analyzed (formatted)            | `false`     |
| `--buffers`           | Include buffer usage info (requires `--analyze`)    | `false`     |
| `--verbose`           | Verbose plan output                                 | `false`     |
| `--no-color`          | Disable colored output                              | TTY-aware   |
| `--version` / `-v`    | Print version                                       | —           |
| `--help` / `-h`       | Show help                                           | —           |

The `NO_COLOR` environment variable also disables color, per
[no-color.org](https://no-color.org).

### Output formats

- `tree` (default) — the colored, annotated tree shown above.
- `json` — pretty-printed Postgres JSON plan; paste into
  [explain.dalibo.com](https://explain.dalibo.com) for a deeper look.
- `raw` — the text-format `EXPLAIN` exactly as Postgres returns it.

## Heuristics (v1)

Inline warnings flag the most common issues:

- **Seq Scan on a large table** — sequential scan with > 10,000
  estimated rows (severity: critical).
- **Row estimate drift** — actual vs. plan rows differ by > 10x;
  suggests `ANALYZE <table>` (severity: warning).
- **External sort** — sort that spilled to disk; suggests `work_mem`
  tuning or an index (severity: critical).
- **Nested Loop blowup** — inner side of a Nested Loop ran > 10,000
  iterations (severity: warning).

## Safety

When `--analyze` is set, Benedictus does two things:

1. **Static check.** Refuses to run if the resolved SQL doesn't start
   with `SELECT` (case-insensitive, after stripping leading whitespace
   and SQL comments). Data-modifying CTEs are also rejected.
2. **Rolled-back transaction.** Wraps the EXPLAIN ANALYZE in
   `relation.klass.transaction(requires_new: true) { …; raise
   ActiveRecord::Rollback }` so the database is untouched on success
   *and* failure.

You can safely `--analyze` any read query without fear of mutating your
database.

## Security note

Benedictus uses `eval` to evaluate the expression you pass in.
**The expression is your own Ruby code, executed in your own
development environment.** Do not pass untrusted input.

## Development

```sh
git clone https://github.com/tonnyaraujo/benedictus
cd benedictus
bundle install
bundle exec rspec spec/benedictus              # unit tests, no DB required
bundle exec rspec spec/integration              # full integration, needs PG
```

Integration tests need a reachable PostgreSQL — see
[`spec/support/dummy_app/README.md`](spec/support/dummy_app/README.md).
A one-line `docker run` is documented there.

## Etymology

Latin *benedictus* = *bene* (well) + *dictus* (said) = "well-said".

## License

MIT. See [`LICENSE`](LICENSE).

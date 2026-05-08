# Benedictus

> A query bem-dita.

A Ruby gem providing a CLI for Rails developers to inspect and understand
the execution plan of any ActiveRecord query — scopes, query objects, or
any object that returns an `ActiveRecord::Relation`. Turns the obscure
PostgreSQL `EXPLAIN` output into a clear, human-readable, colored tree.

## Status

Pre-release (v0.1.0 in development). See `CHANGELOG.md`.

## Installation

Add this line to your application's Gemfile, in the `:development` group:

```ruby
group :development do
  gem "benedictus"
end
```

Then:

```sh
bundle install
```

## Usage

```sh
bundle exec benedictus "User.active.recent"
bundle exec benedictus "User.where(active: true)" --analyze
bundle exec benedictus "OrdersQuery.new(user_id: 123).call" --sql
```

Aliases: `bnd`, `bemdito`.

### Options

| Flag                | Description                                            | Default |
|---------------------|--------------------------------------------------------|---------|
| `--analyze`         | Run `EXPLAIN ANALYZE` inside a rolled-back transaction | false   |
| `--format FORMAT`   | `tree`, `json`, or `raw`                               | `tree`  |
| `--sql`             | Print the SQL being analyzed                           | false   |
| `--buffers`         | Include buffer usage info (requires `--analyze`)       | false   |
| `--verbose`         | Verbose plan output                                    | false   |
| `--no-color`        | Disable colored output                                 | TTY-aware |

The `NO_COLOR` environment variable also disables color.

## Safety

When `--analyze` is set, Benedictus:

1. Refuses to run if the resolved SQL does not start with `SELECT`.
2. Wraps the EXPLAIN ANALYZE in a transaction with explicit rollback.

This means you can safely analyze any read query without fear of mutating
your database. **Do not** rely on this for queries you constructed from
unsanitized user input — the gem is intended for development use.

## Security note

Benedictus uses `eval` to evaluate the expression you pass in. **The
expression is your own Ruby code, executed in your own development
environment.** Do not pass untrusted input.

## License

MIT. See `LICENSE`.

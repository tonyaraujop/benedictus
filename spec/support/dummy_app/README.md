# Dummy Rails App

Minimal Rails app used by `spec/integration/cli_spec.rb` to exercise the
full Benedictus pipeline (boot Rails, evaluate expression, resolve
relation, run EXPLAIN, render).

## Running the integration tests

The tests need a reachable PostgreSQL server. The simplest way locally:

```sh
docker run -d --name benedictus-pg -p 5432:5432 \
  -e POSTGRES_PASSWORD=postgres \
  postgres:16
```

Then from the gem root:

```sh
bundle exec rspec spec/integration
```

If Postgres is not reachable the integration suite is `skip`ped — the
unit suite (`bundle exec rspec spec/benedictus`) runs with no infra.

### Overrides (env vars)

| Variable                    | Default              |
|-----------------------------|----------------------|
| `BENEDICTUS_PG_HOST`        | `127.0.0.1`          |
| `BENEDICTUS_PG_PORT`        | `5432`               |
| `BENEDICTUS_PG_USER`        | `postgres`           |
| `BENEDICTUS_PG_PASSWORD`    | `postgres`           |
| `BENEDICTUS_PG_DB`          | `benedictus_dummy_dev` |

## What's inside

- `config/`: minimal Rails 7+ application boot files
- `app/models/{user,order}.rb`: two models with a few scopes used by the
  integration tests
- `db/schema.rb`: tables + indexes for `users` and `orders`, loaded
  inline by `config/environment.rb`

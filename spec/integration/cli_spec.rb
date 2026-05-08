# frozen_string_literal: true

require "open3"

RSpec.describe "Benedictus CLI integration", :integration do
  ROOT      = File.expand_path("../..", __dir__)
  DUMMY_APP = File.join(ROOT, "spec", "support", "dummy_app")

  def with_pg!
    skip "PostgreSQL not reachable — see spec/support/dummy_app/README.md" unless pg_available?
    @database_ensured ||= ensure_database
  end

  def pg_env
    {
      "host"     => ENV.fetch("BENEDICTUS_PG_HOST", "127.0.0.1"),
      "port"     => ENV.fetch("BENEDICTUS_PG_PORT", "5432").to_i,
      "user"     => ENV.fetch("BENEDICTUS_PG_USER", "postgres"),
      "password" => ENV.fetch("BENEDICTUS_PG_PASSWORD", "postgres")
    }
  end

  def pg_available?
    require "pg"
    PG.connect(pg_env.merge("dbname" => "postgres", "connect_timeout" => 2)).close
    true
  rescue StandardError
    false
  end

  def ensure_database
    require "pg"
    db = ENV.fetch("BENEDICTUS_PG_DB", "benedictus_dummy_dev")
    conn = PG.connect(pg_env.merge("dbname" => "postgres"))
    res  = conn.exec_params("SELECT 1 FROM pg_database WHERE datname = $1", [db])
    conn.exec("CREATE DATABASE #{conn.quote_ident(db)}") if res.ntuples.zero?
    conn.close

    load_schema
  end

  def load_schema
    Dir.chdir(DUMMY_APP) do
      env = ENV.to_h.merge("RAILS_ENV" => "development")
      script = <<~RUBY
        require_relative "config/environment"
        require_relative "db/schema"
      RUBY
      _out, err, status = Open3.capture3(env, "bundle", "exec", "ruby", "-e", script, chdir: DUMMY_APP)
      raise "Schema load failed:\\n#{err}" unless status.success?
    end
  end

  def run_cli(*args)
    env = ENV.to_h.merge("RAILS_ENV" => "development")
    Open3.capture3(env, "bundle", "exec", "benedictus", *args, chdir: DUMMY_APP)
  end

  it "prints --version regardless of working directory" do
    out, _err, status = run_cli("--version")
    expect(status.success?).to be(true)
    expect(out.strip).to eq(Benedictus::VERSION)
  end

  it "renders an EXPLAIN tree for a scope expression" do
    with_pg!
    out, err, status = run_cli("User.active")

    expect(status.exitstatus).to eq(0), "stderr: #{err}\nstdout: #{out}"
    expect(out).to include("Query: User.active")
    expect(out).to match(/Seq Scan|Index Scan/)
  end

  it "exits 3 with a clear error on an unresolvable expression" do
    with_pg!
    out, err, status = run_cli("ThisConstantDefinitelyDoesNotExist")

    expect(status.exitstatus).to eq(3)
    expect(err).to include("benedictus:")
    expect(err).to match(/EvaluationError|NameError|expression/i)
    expect(out).to be_empty
  end

  it "annotates with rolled-back footer when --analyze" do
    with_pg!
    out, err, status = run_cli("User.active", "--analyze")

    expect(status.exitstatus).to eq(0), "stderr: #{err}"
    expect(out).to include("Executed inside rolled-back transaction.")
  end
end

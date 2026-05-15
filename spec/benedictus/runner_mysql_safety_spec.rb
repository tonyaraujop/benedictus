# frozen_string_literal: true

require "stringio"

RSpec.describe Benedictus::Runner, "MySQL ANALYZE safety" do
  let(:mysql_json) { File.read(File.join(FIXTURES_ROOT, "plans", "mysql", "seq_scan.json")) }

  let(:fake_connection) do
    json = mysql_json
    Class.new do
      define_method(:exec_query) { |_sql| Struct.new(:rows).new([[json]]) }
      define_method(:adapter_name) { "Mysql2" }
      define_method(:select_value) { |_sql| "8.0.32-ubuntu" }
    end.new
  end

  let(:fake_klass) do
    conn = fake_connection
    Class.new(ActiveRecord::Base) do
      define_singleton_method(:connection) { conn }
      define_singleton_method(:transaction) do |**_, &blk|
        blk.call
      rescue ActiveRecord::Rollback
        nil
      end
    end
  end

  let(:fake_relation) do
    klass = fake_klass
    Class.new do
      define_method(:to_sql) { "SELECT * FROM users" }
      define_method(:klass) { klass }
    end.new
  end

  let(:expression) { "FakeExpression" }
  let(:output) { StringIO.new }
  let(:error_io) { StringIO.new }

  before do
    stub_const("ActiveRecord::Base", Class.new)
    stub_const("ActiveRecord::Rollback", Class.new(StandardError))
    relation = fake_relation
    stub_const("ActiveRecord::Relation", relation.class)
    stub_const("FakeExpression", relation)
  end

  def runner(opts = {})
    described_class.new(
      expression: expression,
      options: opts,
      output: output,
      error: error_io,
      skip_rails_load: true
    )
  end

  describe "MySQL ANALYZE without --force-analyze" do
    it "raises UnsafeQueryError" do
      expect { runner(analyze: true, "no-color": true).call }
        .to raise_error(Benedictus::UnsafeQueryError, /MySQL ANALYZE.*force-analyze/)
    end

    it "does not raise without --analyze" do
      expect { runner("no-color": true).call }.not_to raise_error
    end
  end

  describe "MySQL ANALYZE with --force-analyze" do
    it "allows ANALYZE and prints warning" do
      # Mock sleep to avoid waiting in tests
      allow_any_instance_of(described_class).to receive(:sleep)

      expect { runner(analyze: true, force_analyze: true, "no-color": true).call }
        .not_to raise_error

      # Check that warning was printed to stderr
      expect(error_io.string).to include("WARNING")
      expect(error_io.string).to include("MySQL ANALYZE will execute this query")
    end

    it "prints warning to stderr" do
      allow_any_instance_of(described_class).to receive(:sleep)

      runner(analyze: true, force_analyze: true).call

      # Warning should be printed to stderr
      expect(error_io.string).to include("WARNING")
      expect(error_io.string).to include("MySQL ANALYZE will execute this query")
      expect(error_io.string).to include("Press Ctrl+C now to cancel")
    end

    it "prints plain warning when NO_COLOR is set" do
      allow_any_instance_of(described_class).to receive(:sleep)
      allow(error_io).to receive(:tty?).and_return(true)
      original_no_color = ENV.fetch("NO_COLOR", nil)
      ENV["NO_COLOR"] = "1"

      runner(analyze: true, force_analyze: true).call

      # Warning should NOT contain ANSI color codes
      expect(error_io.string).not_to match(/\e\[/)

      ENV["NO_COLOR"] = original_no_color
    end
  end

  describe "PostgreSQL ANALYZE" do
    let(:pg_json) { File.read(File.join(FIXTURES_ROOT, "plans", "hash_join.json")) }
    let(:pg_connection) do
      json = pg_json
      Class.new do
        define_method(:exec_query) { |_sql| Struct.new(:rows).new([[json]]) }
        define_method(:adapter_name) { "PostgreSQL" }
      end.new
    end

    before do
      allow(fake_klass).to receive(:connection).and_return(pg_connection)
    end

    it "does not require --force-analyze" do
      expect { runner(analyze: true, "no-color": true).call }
        .not_to raise_error
    end

    it "does not print MySQL warning" do
      runner(analyze: true, "no-color": true).call

      expect(error_io.string).not_to include("MySQL ANALYZE")
    end
  end
end

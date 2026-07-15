# frozen_string_literal: true

RSpec.describe Benedictus::PlanRunner do
  let(:json_plan) { File.read(File.join(FIXTURES_ROOT, "plans", "seq_scan_simple.json")) }

  let(:fake_result) do
    Class.new do
      def initialize(rows)
        @rows = rows
      end

      attr_reader :rows
    end
  end

  let(:fake_connection) do
    Class.new do
      attr_reader :captured_sql

      def initialize(payload)
        @payload = payload
      end

      def exec_query(sql)
        @captured_sql = sql
        Struct.new(:rows).new([[@payload]])
      end

      def adapter_name
        "PostgreSQL"
      end
    end
  end

  let(:fake_klass) do
    conn = fake_connection.new(json_plan)
    klass = Class.new(ActiveRecord::Base) do
      define_singleton_method(:connection) { conn }
      define_singleton_method(:transaction) do |**_, &blk|
        blk.call
      rescue ActiveRecord::Rollback
        nil
      end
    end
    klass.singleton_class.attr_accessor :_conn
    klass._conn = conn
    klass
  end

  let(:relation) do
    klass = fake_klass
    Class.new do
      define_method(:to_sql) { "SELECT 1" }
      define_singleton_method(:new_with_klass) do |k|
        n = new
        n.singleton_class.send(:define_method, :klass) { k }
        n
      end
    end.new_with_klass(klass)
  end

  before do
    stub_const("ActiveRecord::Rollback", Class.new(StandardError))
    stub_const("ActiveRecord::Base", Class.new)
  end

  describe "#call" do
    it "runs EXPLAIN (FORMAT JSON) and returns the parsed plan" do
      result = described_class.call(relation: relation)

      expect(result).to be_an(Array)
      expect(result.first["Plan"]["Node Type"]).to eq("Seq Scan")
    end

    it "wraps the EXPLAIN ANALYZE in a rolled-back transaction when --analyze" do
      klass = relation.klass
      tx_called = false
      klass.singleton_class.send(:remove_method, :transaction)
      klass.define_singleton_method(:transaction) do |**_, &blk|
        tx_called = true
        blk.call
      rescue ActiveRecord::Rollback
        # AR semantics
      end

      described_class.call(relation: relation, analyze: true)
      expect(tx_called).to be(true)
    end

    it "refuses --analyze on non-SELECT SQL" do
      bad_connection = Class.new do
        def adapter_name
          "PostgreSQL"
        end
      end.new

      bad_relation_class = Class.new(ActiveRecord::Base) do
        define_singleton_method(:connection) { bad_connection }
      end

      bad_relation = Class.new do
        define_method(:to_sql) { "UPDATE users SET active = false" }
        define_method(:klass)  { bad_relation_class }
      end.new

      expect { described_class.call(relation: bad_relation, analyze: true) }
        .to raise_error(Benedictus::UnsafeQueryError)
    end

    it "refuses --analyze on a RawSqlAdapter (security review C-2)" do
      adapter = Benedictus::RelationResolver::RawSqlAdapter.new("SELECT 1")

      expect { described_class.call(relation: adapter, analyze: true) }
        .to raise_error(Benedictus::UnsafeQueryError, /raw SQL/)
    end

    it "builds the right options string for --analyze --buffers --verbose" do
      described_class.call(relation: relation, analyze: true, buffers: true, verbose: true)

      sql = relation.klass._conn.captured_sql
      expect(sql).to start_with("EXPLAIN (ANALYZE, BUFFERS, VERBOSE, FORMAT JSON)")
    end

    it "ignores --buffers without --analyze" do
      described_class.call(relation: relation, buffers: true)

      sql = relation.klass._conn.captured_sql
      expect(sql).to start_with("EXPLAIN (FORMAT JSON)")
      expect(sql).not_to include("BUFFERS")
    end

    it "wraps unexpected errors in DatabaseError" do
      err_klass = Class.new do
        def to_sql = "SELECT 1"

        def klass
          c = Class.new
          c.define_singleton_method(:connection) { raise "boom" }
          c
        end
      end

      expect { described_class.call(relation: err_klass.new) }
        .to raise_error(Benedictus::DatabaseError, /Could not detect database adapter.*boom/)
    end
  end

  describe "raw text format" do
    it "returns the AR result unparsed when format is TEXT" do
      result = described_class.call(relation: relation, format: "TEXT")

      expect(result).to respond_to(:rows)
    end
  end
end

# frozen_string_literal: true

require "benedictus/adapters/postgresql_adapter"

RSpec.describe Benedictus::Adapters::PostgresqlAdapter do
  let(:klass) { double("ActiveRecord model") }
  let(:connection) { double("connection") }
  let(:relation) { double("relation", klass: klass, to_sql: "SELECT * FROM users") }
  let(:adapter) { described_class.new(relation) }

  before do
    allow(klass).to receive(:connection).and_return(connection)
  end

  describe "#execute_explain" do
    let(:result) { double("result", rows: [['{"Plan": {}}']]) }

    context "with JSON format" do
      let(:options) { { analyze: false, buffers: false, verbose: false, format: "JSON" } }

      it "builds correct EXPLAIN SQL and returns parsed JSON" do
        expect(connection).to receive(:exec_query)
          .with("EXPLAIN (FORMAT JSON) SELECT * FROM users")
          .and_return(result)

        json_result = adapter.execute_explain(options)

        expect(json_result).to eq({ "Plan" => {} })
      end
    end

    context "with ANALYZE" do
      let(:options) { { analyze: true, buffers: false, verbose: false, format: "JSON" } }

      it "includes ANALYZE in EXPLAIN" do
        expect(connection).to receive(:exec_query)
          .with("EXPLAIN (ANALYZE, FORMAT JSON) SELECT * FROM users")
          .and_return(result)

        adapter.execute_explain(options)
      end
    end

    context "with BUFFERS and ANALYZE" do
      let(:options) { { analyze: true, buffers: true, verbose: false, format: "JSON" } }

      it "includes both ANALYZE and BUFFERS" do
        expect(connection).to receive(:exec_query)
          .with("EXPLAIN (ANALYZE, BUFFERS, FORMAT JSON) SELECT * FROM users")
          .and_return(result)

        adapter.execute_explain(options)
      end
    end

    context "with BUFFERS but no ANALYZE" do
      let(:options) { { analyze: false, buffers: true, verbose: false, format: "JSON" } }

      it "excludes BUFFERS (requires ANALYZE)" do
        expect(connection).to receive(:exec_query)
          .with("EXPLAIN (FORMAT JSON) SELECT * FROM users")
          .and_return(result)

        adapter.execute_explain(options)
      end
    end

    context "with VERBOSE" do
      let(:options) { { analyze: false, buffers: false, verbose: true, format: "JSON" } }

      it "includes VERBOSE" do
        expect(connection).to receive(:exec_query)
          .with("EXPLAIN (VERBOSE, FORMAT JSON) SELECT * FROM users")
          .and_return(result)

        adapter.execute_explain(options)
      end
    end

    context "with TEXT format" do
      let(:options) { { analyze: false, buffers: false, verbose: false, format: "TEXT" } }
      let(:text_result) { double("result") }

      it "returns raw result without parsing" do
        expect(connection).to receive(:exec_query)
          .with("EXPLAIN (FORMAT TEXT) SELECT * FROM users")
          .and_return(text_result)

        result = adapter.execute_explain(options)

        expect(result).to eq(text_result)
      end
    end
  end

  describe "#parse_explain" do
    it "returns raw result unchanged" do
      raw = { "Plan" => { "Node Type" => "Seq Scan" } }
      expect(adapter.parse_explain(raw)).to eq(raw)
    end
  end

  describe "#normalize_node" do
    it "returns node data unchanged (pass-through)" do
      node_data = { "Node Type" => "Seq Scan", "Relation Name" => "users" }
      expect(adapter.normalize_node(node_data)).to eq(node_data)
    end
  end

  describe "#capabilities" do
    it "supports all PostgreSQL features" do
      expect(adapter.capabilities).to eq(
        json_format: true,
        costs: true,
        analyze: true,
        buffers: true,
        timing: true,
        actual_rows: true
      )
    end
  end

  describe "#supported_heuristics" do
    it "supports all 5 heuristics" do
      heuristics = adapter.supported_heuristics
      expect(heuristics).to include(Benedictus::Heuristics::SeqScanOnLargeTable)
      expect(heuristics).to include(Benedictus::Heuristics::RowEstimateDrift)
      expect(heuristics).to include(Benedictus::Heuristics::ExternalSort)
      expect(heuristics).to include(Benedictus::Heuristics::NestedLoopBlowup)
      expect(heuristics).to include(Benedictus::Heuristics::ExpensivePerRowScan)
      expect(heuristics.size).to eq(5)
    end
  end

  describe "#database_name" do
    it "returns 'Postgresql'" do
      expect(adapter.database_name).to eq("Postgresql")
    end
  end
end

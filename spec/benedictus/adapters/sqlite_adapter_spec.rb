# frozen_string_literal: true

require "benedictus/adapters/sqlite_adapter"

RSpec.describe Benedictus::Adapters::SqliteAdapter do
  let(:klass) { double("ActiveRecord model") }
  let(:connection) { double("connection") }
  let(:relation) { double("relation", klass: klass, to_sql: "SELECT * FROM users") }
  let(:adapter) { described_class.new(relation) }

  before do
    allow(klass).to receive(:connection).and_return(connection)
  end

  describe "#execute_explain" do
    let(:result) { double("result", rows: [[2, 0, 0, "SCAN TABLE users"]]) }

    it "builds EXPLAIN QUERY PLAN SQL" do
      expect(connection).to receive(:exec_query)
        .with("EXPLAIN QUERY PLAN SELECT * FROM users")
        .and_return(result)

      adapter.execute_explain({})
    end

    it "returns text output in pipe-delimited format" do
      allow(connection).to receive(:exec_query).and_return(result)

      text_result = adapter.execute_explain({})

      expect(text_result).to eq("2|0|0|SCAN TABLE users")
    end

    it "handles multiple rows" do
      multi_result = double("result", rows: [
                              [2, 0, 0, "SCAN TABLE orders"],
                              [5, 0, 0, "SEARCH TABLE users USING INTEGER PRIMARY KEY (rowid=?)"]
                            ])
      allow(connection).to receive(:exec_query).and_return(multi_result)

      text_result = adapter.execute_explain({})

      expect(text_result).to include("SCAN TABLE orders")
      expect(text_result).to include("SEARCH TABLE users")
    end
  end

  describe "#parse_explain" do
    context "with seq scan fixture" do
      let(:text_output) { File.read(File.join(FIXTURES_ROOT, "plans", "sqlite", "seq_scan.txt")) }

      it "transforms text to PostgreSQL-like structure" do
        result = adapter.parse_explain(text_output)

        expect(result).to be_an(Array)
        expect(result.first).to have_key("Plan")
        expect(result.first).to have_key("Planning Time")
        expect(result.first).to have_key("Execution Time")
        expect(result.first).to have_key("Triggers")
      end

      it "parses SCAN TABLE as Seq Scan" do
        result = adapter.parse_explain(text_output)
        plan = result.first["Plan"]

        expect(plan["Node Type"]).to eq("Seq Scan")
        expect(plan["Relation Name"]).to eq("users")
        expect(plan["Total Cost"]).to eq(0.0)
        expect(plan["Plan Rows"]).to eq(0)
      end
    end

    context "with index scan fixture" do
      let(:text_output) { File.read(File.join(FIXTURES_ROOT, "plans", "sqlite", "index_scan.txt")) }

      it "parses SEARCH TABLE ... USING INDEX as Index Scan" do
        result = adapter.parse_explain(text_output)
        plan = result.first["Plan"]

        expect(plan["Node Type"]).to eq("Index Scan")
        expect(plan["Relation Name"]).to eq("users")
        expect(plan["Index Name"]).to eq("index_users_on_active")
      end
    end

    context "with sort fixture" do
      let(:text_output) { File.read(File.join(FIXTURES_ROOT, "plans", "sqlite", "sort.txt")) }

      it "parses USE TEMP B-TREE FOR ORDER BY as Sort with child" do
        result = adapter.parse_explain(text_output)
        plan = result.first["Plan"]

        expect(plan["Node Type"]).to eq("Sort")
        expect(plan["Plans"]).to be_an(Array)
        expect(plan["Plans"].size).to eq(1)

        child = plan["Plans"][0]
        expect(child["Node Type"]).to eq("Seq Scan")
        expect(child["Relation Name"]).to eq("users")
      end
    end

    context "with join fixture" do
      let(:text_output) { File.read(File.join(FIXTURES_ROOT, "plans", "sqlite", "join.txt")) }

      it "creates Nested Loop for multiple root nodes" do
        result = adapter.parse_explain(text_output)
        plan = result.first["Plan"]

        expect(plan["Node Type"]).to eq("Nested Loop")
        expect(plan["Plans"]).to be_an(Array)
        expect(plan["Plans"].size).to eq(2)

        # First child - orders table
        first_child = plan["Plans"][0]
        expect(first_child["Node Type"]).to eq("Seq Scan")
        expect(first_child["Relation Name"]).to eq("orders")

        # Second child - users table with primary key lookup
        second_child = plan["Plans"][1]
        expect(second_child["Node Type"]).to eq("Index Scan")
        expect(second_child["Relation Name"]).to eq("users")
        expect(second_child["Index Name"]).to eq("PRIMARY")
      end
    end
  end

  describe "#normalize_node" do
    it "returns node data unchanged (normalization happens in parse_explain)" do
      node_data = { "Node Type" => "Seq Scan", "Relation Name" => "users" }
      expect(adapter.normalize_node(node_data)).to eq(node_data)
    end
  end

  describe "#capabilities" do
    it "reports SQLite capabilities (all false)" do
      caps = adapter.capabilities

      expect(caps[:json_format]).to be false
      expect(caps[:costs]).to be false
      expect(caps[:analyze]).to be false
      expect(caps[:buffers]).to be false
      expect(caps[:timing]).to be false
      expect(caps[:actual_rows]).to be false
    end
  end

  describe "#supported_heuristics" do
    it "supports only basic SeqScanOnLargeTable heuristic" do
      heuristics = adapter.supported_heuristics

      expect(heuristics).to include(Benedictus::Heuristics::SeqScanOnLargeTable)
      expect(heuristics.size).to eq(1)

      # Should NOT include heuristics requiring costs/timing/actual rows
      expect(heuristics).not_to include(Benedictus::Heuristics::RowEstimateDrift)
      expect(heuristics).not_to include(Benedictus::Heuristics::ExternalSort)
      expect(heuristics).not_to include(Benedictus::Heuristics::NestedLoopBlowup)
      expect(heuristics).not_to include(Benedictus::Heuristics::ExpensivePerRowScan)
    end
  end

  describe "#database_name" do
    it "returns 'Sqlite'" do
      expect(adapter.database_name).to eq("Sqlite")
    end
  end

  describe "detail parsing" do
    it "parses SCAN TABLE pattern" do
      text = "2|0|0|SCAN TABLE products"
      result = adapter.parse_explain(text)
      plan = result.first["Plan"]

      expect(plan["Node Type"]).to eq("Seq Scan")
      expect(plan["Relation Name"]).to eq("products")
    end

    it "parses SEARCH TABLE with INDEX pattern" do
      text = "3|0|0|SEARCH TABLE orders USING INDEX idx_created_at (created_at>?)"
      result = adapter.parse_explain(text)
      plan = result.first["Plan"]

      expect(plan["Node Type"]).to eq("Index Scan")
      expect(plan["Relation Name"]).to eq("orders")
      expect(plan["Index Name"]).to eq("idx_created_at")
    end

    it "parses SEARCH TABLE with PRIMARY KEY pattern" do
      text = "4|0|0|SEARCH TABLE users USING INTEGER PRIMARY KEY (rowid=?)"
      result = adapter.parse_explain(text)
      plan = result.first["Plan"]

      expect(plan["Node Type"]).to eq("Index Scan")
      expect(plan["Relation Name"]).to eq("users")
      expect(plan["Index Name"]).to eq("PRIMARY")
    end

    it "parses USE TEMP B-TREE FOR ORDER BY" do
      text = "5|0|0|USE TEMP B-TREE FOR ORDER BY"
      result = adapter.parse_explain(text)
      plan = result.first["Plan"]

      expect(plan["Node Type"]).to eq("Sort")
    end

    it "parses USE TEMP B-TREE FOR GROUP BY" do
      text = "6|0|0|USE TEMP B-TREE FOR GROUP BY"
      result = adapter.parse_explain(text)
      plan = result.first["Plan"]

      expect(plan["Node Type"]).to eq("Aggregate")
    end

    it "handles unknown operations gracefully" do
      text = "7|0|0|SOME UNKNOWN OPERATION"
      result = adapter.parse_explain(text)
      plan = result.first["Plan"]

      expect(plan["Node Type"]).to eq("Unknown")
    end
  end

  describe "tree building with parent-child relationships" do
    it "builds tree with nested operations" do
      text = <<~EXPLAIN
        2|0|0|USE TEMP B-TREE FOR ORDER BY
        3|2|0|SCAN TABLE users
        4|3|0|USE TEMP B-TREE FOR GROUP BY
      EXPLAIN

      result = adapter.parse_explain(text)
      plan = result.first["Plan"]

      # Root should be Sort
      expect(plan["Node Type"]).to eq("Sort")
      expect(plan["Plans"]).to be_an(Array)

      # Child should be Seq Scan
      child = plan["Plans"][0]
      expect(child["Node Type"]).to eq("Seq Scan")
      expect(child["Relation Name"]).to eq("users")

      # Grandchild should be Aggregate
      grandchild = child["Plans"][0]
      expect(grandchild["Node Type"]).to eq("Aggregate")
    end
  end
end

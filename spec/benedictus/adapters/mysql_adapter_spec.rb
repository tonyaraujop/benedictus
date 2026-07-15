# frozen_string_literal: true

require "benedictus/adapters/mysql_adapter"

RSpec.describe Benedictus::Adapters::MysqlAdapter do
  let(:klass) { double("ActiveRecord model") }
  let(:connection) { double("connection") }
  let(:relation) { double("relation", klass: klass, to_sql: "SELECT * FROM users") }
  let(:adapter) { described_class.new(relation) }

  before do
    allow(klass).to receive(:connection).and_return(connection)
  end

  describe "#execute_explain" do
    let(:mysql_json) { File.read(File.join(FIXTURES_ROOT, "plans", "mysql", "seq_scan.json")) }
    let(:result) { double("result", rows: [[mysql_json]]) }

    it "builds EXPLAIN FORMAT=JSON SQL" do
      expect(connection).to receive(:exec_query)
        .with("EXPLAIN FORMAT=JSON SELECT * FROM users")
        .and_return(result)

      adapter.execute_explain({})
    end

    it "returns PostgreSQL-format array" do
      allow(connection).to receive(:exec_query).and_return(result)

      json_result = adapter.execute_explain({})

      # execute_explain now returns transformed PostgreSQL format
      expect(json_result).to be_an(Array)
      expect(json_result.first).to have_key("Plan")
      expect(json_result.first).to have_key("Planning Time")
    end
  end

  describe "#parse_explain" do
    let(:mysql_json) { JSON.parse(File.read(File.join(FIXTURES_ROOT, "plans", "mysql", "seq_scan.json"))) }

    it "transforms MySQL JSON to PostgreSQL-like structure" do
      result = adapter.parse_explain(mysql_json)

      expect(result).to be_an(Array)
      expect(result.first).to have_key("Plan")
      expect(result.first).to have_key("Planning Time")
      expect(result.first).to have_key("Execution Time")
      expect(result.first).to have_key("Triggers")
    end

    it "converts MySQL table scan to Seq Scan node" do
      result = adapter.parse_explain(mysql_json)
      plan = result.first["Plan"]

      expect(plan["Node Type"]).to eq("Seq Scan")
      expect(plan["Relation Name"]).to eq("users")
      expect(plan["Plan Rows"]).to eq(1500)
      expect(plan["Total Cost"]).to eq(155.0) # read_cost (125) + eval_cost (30)
    end

    context "with index scan fixture" do
      let(:mysql_json) { JSON.parse(File.read(File.join(FIXTURES_ROOT, "plans", "mysql", "index_scan.json"))) }

      it "converts MySQL ref access to Index Scan" do
        result = adapter.parse_explain(mysql_json)
        plan = result.first["Plan"]

        expect(plan["Node Type"]).to eq("Index Scan")
        expect(plan["Index Name"]).to eq("index_users_on_active")
        expect(plan["Plan Rows"]).to eq(100)
        expect(plan["Total Cost"]).to eq(10.51)
      end
    end

    context "with join fixture" do
      let(:mysql_json) { JSON.parse(File.read(File.join(FIXTURES_ROOT, "plans", "mysql", "join.json"))) }

      it "converts MySQL nested_loop to Nested Loop node with children" do
        result = adapter.parse_explain(mysql_json)
        plan = result.first["Plan"]

        expect(plan["Node Type"]).to eq("Nested Loop")
        expect(plan["Plans"]).to be_an(Array)
        expect(plan["Plans"].size).to eq(2)

        # First child - orders table (seq scan)
        first_child = plan["Plans"][0]
        expect(first_child["Node Type"]).to eq("Seq Scan")
        expect(first_child["Relation Name"]).to eq("orders")

        # Second child - users table (index scan)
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
    it "reports MySQL capabilities" do
      caps = adapter.capabilities

      expect(caps[:json_format]).to be true
      expect(caps[:costs]).to be true
      expect(caps[:analyze]).to be false # Safety: disabled by default
      expect(caps[:buffers]).to be false
      expect(caps[:timing]).to be false
      expect(caps[:actual_rows]).to be false
    end
  end

  describe "#supported_heuristics" do
    it "supports subset of heuristics compatible with MySQL" do
      heuristics = adapter.supported_heuristics

      expect(heuristics).to include(Benedictus::Heuristics::SeqScanOnLargeTable)
      expect(heuristics).to include(Benedictus::Heuristics::RowEstimateDrift)
      expect(heuristics.size).to eq(2)

      # Should NOT include PostgreSQL-specific heuristics
      expect(heuristics).not_to include(Benedictus::Heuristics::ExternalSort)
      expect(heuristics).not_to include(Benedictus::Heuristics::NestedLoopBlowup)
      expect(heuristics).not_to include(Benedictus::Heuristics::ExpensivePerRowScan)
    end
  end

  describe "#database_name" do
    it "returns 'Mysql'" do
      expect(adapter.database_name).to eq("Mysql")
    end
  end

  describe "ANALYZE support" do
    let(:connection_with_version) do
      version_string = version
      Class.new do
        define_method(:exec_query) { |_sql| Struct.new(:rows).new([['{"query_block": {}}']]) }
        define_method(:adapter_name) { "Mysql2" }
        define_method(:select_value) { |_sql| version_string }
      end.new
    end

    before do
      allow(klass).to receive(:connection).and_return(connection_with_version)
    end

    context "with MySQL 8.0.18+" do
      let(:version) { "8.0.32-ubuntu" }

      it "supports ANALYZE" do
        expect { adapter.execute_explain(analyze: true) }.not_to raise_error
      end
    end

    context "with MySQL 8.0.17" do
      let(:version) { "8.0.17" }

      it "raises UnsupportedDatabaseError" do
        expect { adapter.execute_explain(analyze: true) }
          .to raise_error(Benedictus::UnsupportedDatabaseError, /MySQL >= 8.0.18/)
      end
    end

    context "with MySQL 5.7" do
      let(:version) { "5.7.40" }

      it "raises UnsupportedDatabaseError" do
        expect { adapter.execute_explain(analyze: true) }
          .to raise_error(Benedictus::UnsupportedDatabaseError, /MySQL >= 8.0.18/)
      end
    end

    context "when version detection fails" do
      let(:version) { nil }

      before do
        allow(connection_with_version).to receive(:select_value).and_raise(StandardError)
      end

      it "raises UnsupportedDatabaseError (assumes old version)" do
        expect { adapter.execute_explain(analyze: true) }
          .to raise_error(Benedictus::UnsupportedDatabaseError, /MySQL >= 8.0.18/)
      end
    end
  end

  describe "access type mapping" do
    let(:connection_stub) { double("connection") }
    let(:result_stub) do
      json_template = '{"query_block": {"table": {"table_name": "test", "access_type": "%s", ' \
                      '"rows_examined_per_scan": 100, "cost_info": {"read_cost": "10", "eval_cost": "5"}}}}'
      double("result", rows: [[json_template]])
    end

    before do
      allow(klass).to receive(:connection).and_return(connection_stub)
      allow(connection_stub).to receive(:exec_query).and_return(result_stub)
    end

    it "maps ALL to Seq Scan" do
      json_str = '{"query_block": {"table": {"table_name": "test", "access_type": "ALL", ' \
                 '"rows_examined_per_scan": 100, "cost_info": {"read_cost": "10", "eval_cost": "5"}}}}'
      mysql_json = JSON.parse(json_str)

      result = adapter.parse_explain(mysql_json)
      expect(result.first["Plan"]["Node Type"]).to eq("Seq Scan")
    end

    it "maps ref to Index Scan" do
      json_str = '{"query_block": {"table": {"table_name": "test", "access_type": "ref", "key": "idx_test", ' \
                 '"rows_examined_per_scan": 10, "cost_info": {"read_cost": "1", "eval_cost": "0.5"}}}}'
      mysql_json = JSON.parse(json_str)

      result = adapter.parse_explain(mysql_json)
      expect(result.first["Plan"]["Node Type"]).to eq("Index Scan")
    end

    it "maps eq_ref to Index Scan" do
      json_str = '{"query_block": {"table": {"table_name": "test", "access_type": "eq_ref", ' \
                 '"rows_examined_per_scan": 1, "cost_info": {"read_cost": "1", "eval_cost": "0.1"}}}}'
      mysql_json = JSON.parse(json_str)

      result = adapter.parse_explain(mysql_json)
      expect(result.first["Plan"]["Node Type"]).to eq("Index Scan")
    end
  end
end

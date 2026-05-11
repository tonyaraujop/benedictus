# frozen_string_literal: true

RSpec.describe Benedictus::Heuristics::ExpensivePerRowScan do
  def scan(node_type: "Seq Scan", relation_name: "users", startup_cost: 0.0, total_cost: 100.0, plan_rows: 100,
           children: [])
    Benedictus::Plan::Node.new({
                                 "Node Type" => node_type,
                                 "Relation Name" => relation_name,
                                 "Startup Cost" => startup_cost,
                                 "Total Cost" => total_cost,
                                 "Plan Rows" => plan_rows
                               }, children: children)
  end

  describe "#apply" do
    it "fires on a Seq Scan whose per-row cost exceeds the default threshold" do
      n = scan(total_cost: 49_318.79, plan_rows: 519)

      warnings = described_class.new.apply(n)

      expect(warnings.length).to eq(1)
      expect(warnings.first.code).to eq(:expensive_per_row_scan)
      expect(warnings.first.message).to include("95")
      expect(warnings.first.message).to include("519")
    end

    it "does not fire on a normal scan" do
      n = scan(total_cost: 16.90, plan_rows: 345)
      expect(described_class.new.apply(n)).to be_empty
    end

    it "fires on Index Scan / Index Only Scan / Bitmap Heap Scan when per-row cost is high" do
      ["Index Scan", "Index Only Scan", "Bitmap Heap Scan"].each do |type|
        n = scan(node_type: type, total_cost: 5_000.0, plan_rows: 100)
        expect(described_class.new.apply(n).length).to eq(1)
      end
    end

    it "ignores non-scan nodes" do
      n = scan(node_type: "Hash Join", total_cost: 10_000.0, plan_rows: 10)
      expect(described_class.new.apply(n)).to be_empty
    end

    it "promotes severity to :critical when correlated subplan children are present" do
      subplan_a = Benedictus::Plan::Node.new({
                                               "Node Type" => "Aggregate",
                                               "Parent Relationship" => "SubPlan",
                                               "Subplan Name" => "SubPlan 1"
                                             })
      n = scan(total_cost: 49_318.79, plan_rows: 519, children: [subplan_a])

      warning = described_class.new.apply(n).first

      expect(warning.severity).to eq(:critical)
      expect(warning.message).to include("SubPlan 1")
      expect(warning.suggestion).to match(/JOIN|LATERAL|window/i)
    end

    it "stays :warning when no subplan children are detected" do
      n = scan(total_cost: 5_000.0, plan_rows: 100)
      warning = described_class.new.apply(n).first

      expect(warning.severity).to eq(:warning)
      expect(warning.suggestion).to match(/filter|function/i)
    end

    it "respects a custom threshold" do
      n = scan(total_cost: 100.0, plan_rows: 100) # per-row 1.0

      expect(described_class.new(threshold: 0.5).apply(n).length).to eq(1)
      expect(described_class.new(threshold: 2.0).apply(n)).to be_empty
    end

    it "skips nodes with zero or missing rows" do
      expect(described_class.new.apply(scan(plan_rows: 0))).to be_empty
      n_no_rows = Benedictus::Plan::Node.new({ "Node Type" => "Seq Scan", "Total Cost" => 100.0 })
      expect(described_class.new.apply(n_no_rows)).to be_empty
    end

    it "fires against the scan_with_subplans fixture (matches user-reported case)" do
      tree = Benedictus::Plan::Parser.parse(fixture_plan("scan_with_subplans"))
      seq_scan = tree.each_node.find { |n| n.node_type == "Seq Scan" }

      warnings = described_class.new.apply(seq_scan)

      expect(warnings.length).to eq(1)
      expect(warnings.first.severity).to eq(:critical)
      expect(warnings.first.message).to include("stars")
      expect(warnings.first.message).to match(/SubPlan 1.*SubPlan 2|SubPlan 2.*SubPlan 1/)
    end
  end
end

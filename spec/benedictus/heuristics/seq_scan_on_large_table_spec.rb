# frozen_string_literal: true

RSpec.describe Benedictus::Heuristics::SeqScanOnLargeTable do
  def node(node_type:, plan_rows: nil, relation_name: nil)
    Benedictus::Plan::Node.new({
                                 "Node Type" => node_type, "Plan Rows" => plan_rows, "Relation Name" => relation_name
                               })
  end

  it "fires on a Seq Scan with > 10,000 estimated rows" do
    warnings = described_class.apply(node(node_type: "Seq Scan", plan_rows: 50_000, relation_name: "orders"))

    expect(warnings.length).to eq(1)
    expect(warnings.first.severity).to eq(:critical)
    expect(warnings.first.code).to eq(:seq_scan_on_large_table)
    expect(warnings.first.message).to include("50000")
    expect(warnings.first.suggestion).to include("orders")
  end

  it "does not fire on a Seq Scan below threshold" do
    expect(described_class.apply(node(node_type: "Seq Scan", plan_rows: 100))).to be_empty
  end

  it "does not fire at exactly the threshold" do
    expect(described_class.apply(node(node_type: "Seq Scan", plan_rows: 10_000))).to be_empty
  end

  it "does not fire on non-Seq-Scan nodes" do
    expect(described_class.apply(node(node_type: "Index Scan", plan_rows: 1_000_000))).to be_empty
  end
end

# frozen_string_literal: true

RSpec.describe Benedictus::Heuristics::RowEstimateDrift do
  def node(plan_rows:, actual_rows:, relation_name: "users")
    Benedictus::Plan::Node.new({
                                 "Node Type" => "Seq Scan",
                                 "Plan Rows" => plan_rows,
                                 "Actual Rows" => actual_rows,
                                 "Relation Name" => relation_name
                               })
  end

  it "fires when actual is >10x the estimate" do
    warnings = described_class.apply(node(plan_rows: 1_000, actual_rows: 50_000))

    expect(warnings.length).to eq(1)
    expect(warnings.first.severity).to eq(:warning)
    expect(warnings.first.code).to eq(:row_estimate_drift)
    expect(warnings.first.suggestion).to include("ANALYZE users")
  end

  it "fires when estimate is >10x the actual" do
    warnings = described_class.apply(node(plan_rows: 50_000, actual_rows: 1_000))

    expect(warnings.length).to eq(1)
    expect(warnings.first.message).to match(/drift/i)
  end

  it "does not fire below 10x drift" do
    expect(described_class.apply(node(plan_rows: 1_000, actual_rows: 5_000))).to be_empty
  end

  it "does not fire when the plan was not analyzed" do
    n = Benedictus::Plan::Node.new({ "Node Type" => "Seq Scan", "Plan Rows" => 1000 })
    expect(described_class.apply(n)).to be_empty
  end

  it "treats a zero plan_rows as 1 to avoid division by zero" do
    expect { described_class.apply(node(plan_rows: 0, actual_rows: 1_000_000)) }.not_to raise_error
    warnings = described_class.apply(node(plan_rows: 0, actual_rows: 1_000_000))
    expect(warnings).not_to be_empty
  end

  it "omits the suggestion when the node has no relation_name" do
    n = Benedictus::Plan::Node.new({
                                     "Node Type" => "Seq Scan", "Plan Rows" => 100, "Actual Rows" => 5000
                                   })
    warnings = described_class.apply(n)
    expect(warnings.first.suggestion).to be_nil
  end
end

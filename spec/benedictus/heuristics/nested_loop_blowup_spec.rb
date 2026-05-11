# frozen_string_literal: true

RSpec.describe Benedictus::Heuristics::NestedLoopBlowup do
  def loop_node(inner_loops: nil)
    inner = Benedictus::Plan::Node.new({
                                         "Node Type" => "Index Scan",
                                         "Parent Relationship" => "Inner",
                                         "Actual Loops" => inner_loops
                                       })
    outer = Benedictus::Plan::Node.new({ "Node Type" => "Seq Scan", "Parent Relationship" => "Outer" })
    Benedictus::Plan::Node.new({ "Node Type" => "Nested Loop" }, children: [outer, inner])
  end

  it "fires when the inner side ran > 10,000 loops" do
    warnings = described_class.apply(loop_node(inner_loops: 50_000))

    expect(warnings.length).to eq(1)
    expect(warnings.first.severity).to eq(:warning)
    expect(warnings.first.code).to eq(:nested_loop_blowup)
    expect(warnings.first.message).to include("50000")
  end

  it "does not fire under threshold" do
    expect(described_class.apply(loop_node(inner_loops: 100))).to be_empty
  end

  it "does not fire when the inner side has no Actual Loops (no analyze)" do
    expect(described_class.apply(loop_node(inner_loops: nil))).to be_empty
  end

  it "does not fire on non-Nested-Loop nodes" do
    n = Benedictus::Plan::Node.new({ "Node Type" => "Hash Join" })
    expect(described_class.apply(n)).to be_empty
  end

  it "fires against the real nested_loop fixture" do
    tree = Benedictus::Plan::Parser.parse(fixture_plan("nested_loop"))
    expect(described_class.apply(tree.root)).not_to be_empty
  end
end

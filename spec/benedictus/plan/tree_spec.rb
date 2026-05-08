# frozen_string_literal: true

RSpec.describe Benedictus::Plan::Tree do
  let(:tree) { Benedictus::Plan::Parser.parse(fixture_plan("hash_join")) }

  describe "#each_node" do
    it "visits every node depth-first" do
      types = tree.each_node.map(&:node_type)

      expect(types).to eq(["Hash Join", "Seq Scan", "Hash", "Index Scan"])
    end

    it "returns an enumerator without a block" do
      expect(tree.each_node).to be_a(Enumerator)
    end
  end

  describe "#total_cost" do
    it "exposes the root node's total cost" do
      expect(tree.total_cost).to eq(1834.21)
    end
  end

  describe "#total_time" do
    it "prefers the envelope's execution_time when present" do
      expect(tree.total_time).to eq(412.918)
    end

    it "falls back to the root's actual_total_time when no execution_time" do
      raw = fixture_plan("seq_scan_large_analyzed")
      raw.first.delete("Execution Time")
      t = Benedictus::Plan::Parser.parse(raw)

      expect(t.total_time).to eq(389.245)
    end
  end

  describe "#warnings" do
    it "aggregates warnings across all nodes" do
      tree.root.warnings << "outer"
      tree.root.children.first.warnings << "inner-1"
      tree.root.children.last.children.first.warnings << "deep"

      expect(tree.warnings).to eq(["outer", "inner-1", "deep"])
    end
  end
end

# frozen_string_literal: true

RSpec.describe Benedictus::Heuristics::Registry do
  describe "#annotate" do
    it "annotates nodes with warnings from all registered heuristics" do
      tree = Benedictus::Plan::Parser.parse(fixture_plan("hash_join"))

      described_class.new.annotate(tree)

      seq_scan = tree.each_node.find { |n| n.node_type == "Seq Scan" }
      expect(seq_scan.warnings.map(&:code)).to include(:seq_scan_on_large_table)
      expect(seq_scan.warnings.map(&:code)).to include(:row_estimate_drift)
    end

    it "annotates the external-sort fixture with the external_sort warning" do
      tree = Benedictus::Plan::Parser.parse(fixture_plan("sort_external"))

      described_class.new.annotate(tree)
      sort = tree.each_node.find { |n| n.node_type == "Sort" }

      expect(sort.warnings.map(&:code)).to include(:external_sort)
    end

    it "annotates the nested-loop fixture with the nested_loop_blowup warning" do
      tree = Benedictus::Plan::Parser.parse(fixture_plan("nested_loop"))

      described_class.new.annotate(tree)

      expect(tree.root.warnings.map(&:code)).to include(:nested_loop_blowup)
    end

    it "leaves a clean Index Scan without warnings" do
      tree = Benedictus::Plan::Parser.parse(fixture_plan("index_scan"))

      described_class.new.annotate(tree)

      expect(tree.root.warnings).to be_empty
    end

    it "supports a custom heuristic list" do
      custom = Class.new(Benedictus::Heuristics::Base) do
        def apply(_node)
          [Benedictus::Heuristics::Warning.new(severity: :info, code: :always, message: "yo")]
        end
      end

      tree = Benedictus::Plan::Parser.parse(fixture_plan("seq_scan_simple"))
      described_class.new([custom]).annotate(tree)

      expect(tree.root.warnings.map(&:code)).to eq([:always])
    end
  end
end

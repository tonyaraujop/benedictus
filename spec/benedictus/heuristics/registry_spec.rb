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

    describe "config: hash routes thresholds to matching heuristics" do
      it "lowering :seq_scan_threshold makes a small-table Seq Scan fire" do
        tree = Benedictus::Plan::Parser.parse(fixture_plan("seq_scan_simple"))
        # plan_rows = 1500, default threshold 10_000 → no warning by default
        expect(tree.root.warnings).to be_empty

        described_class.new(config: { seq_scan_threshold: 100 }).annotate(tree)

        expect(tree.root.warnings.map(&:code)).to include(:seq_scan_on_large_table)
      end

      it "lowering :per_row_cost_threshold catches normal scans" do
        tree = Benedictus::Plan::Parser.parse(fixture_plan("seq_scan_simple"))

        described_class.new(config: { per_row_cost_threshold: 0.001 }).annotate(tree)

        expect(tree.root.warnings.map(&:code)).to include(:expensive_per_row_scan)
      end

      it "the new ExpensivePerRowScan heuristic fires on the scan_with_subplans fixture by default" do
        tree = Benedictus::Plan::Parser.parse(fixture_plan("scan_with_subplans"))
        described_class.new.annotate(tree)

        seq_scan = tree.each_node.find { |n| n.node_type == "Seq Scan" }
        expect(seq_scan.warnings.map(&:code)).to include(:expensive_per_row_scan)
        expect(seq_scan.warnings.find { |w| w.code == :expensive_per_row_scan }.severity).to eq(:critical)
      end
    end

    describe "adapter filtering" do
      it "filters heuristics based on adapter.supported_heuristics" do
        # Create a mock adapter that only supports SeqScanOnLargeTable
        adapter = double("adapter",
                         supported_heuristics: [Benedictus::Heuristics::SeqScanOnLargeTable])

        tree = Benedictus::Plan::Parser.parse(fixture_plan("hash_join"))
        registry = described_class.new(adapter: adapter)
        registry.annotate(tree)

        # Only SeqScanOnLargeTable should fire
        seq_scan = tree.each_node.find { |n| n.node_type == "Seq Scan" }
        expect(seq_scan.warnings.map(&:code)).to include(:seq_scan_on_large_table)
        # RowEstimateDrift should NOT fire (filtered out)
        expect(seq_scan.warnings.map(&:code)).not_to include(:row_estimate_drift)
      end

      it "uses all heuristics when no adapter provided" do
        tree = Benedictus::Plan::Parser.parse(fixture_plan("hash_join"))
        registry = described_class.new
        registry.annotate(tree)

        seq_scan = tree.each_node.find { |n| n.node_type == "Seq Scan" }
        # Both should fire with no adapter
        expect(seq_scan.warnings.map(&:code)).to include(:seq_scan_on_large_table)
        expect(seq_scan.warnings.map(&:code)).to include(:row_estimate_drift)
      end

      it "filters to MySQL-compatible heuristics" do
        adapter = double("adapter",
                         supported_heuristics: [
                           Benedictus::Heuristics::SeqScanOnLargeTable,
                           Benedictus::Heuristics::RowEstimateDrift
                         ])

        tree = Benedictus::Plan::Parser.parse(fixture_plan("sort_external"))
        registry = described_class.new(adapter: adapter)
        registry.annotate(tree)

        sort = tree.each_node.find { |n| n.node_type == "Sort" }
        # ExternalSort should NOT fire (PostgreSQL-specific)
        expect(sort.warnings.map(&:code)).not_to include(:external_sort)
      end

      it "filters to SQLite-compatible heuristics (only SeqScanOnLargeTable)" do
        adapter = double("adapter",
                         supported_heuristics: [Benedictus::Heuristics::SeqScanOnLargeTable])

        tree = Benedictus::Plan::Parser.parse(fixture_plan("nested_loop"))
        registry = described_class.new(adapter: adapter)
        registry.annotate(tree)

        # NestedLoopBlowup should NOT fire (requires actual_loops)
        expect(tree.root.warnings.map(&:code)).not_to include(:nested_loop_blowup)
      end
    end
  end
end

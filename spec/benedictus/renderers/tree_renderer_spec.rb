# frozen_string_literal: true

require "stringio"

RSpec.describe Benedictus::Renderers::TreeRenderer do
  def render(name, **opts)
    tree = Benedictus::Plan::Parser.parse(fixture_plan(name))
    described_class.new(tree, expression: "Demo.expression", color: false, **opts).render
  end

  def snapshot(name)
    path = File.join(FIXTURES_ROOT, "snapshots", "#{name}.txt")
    File.read(path).chomp
  end

  describe "#render — snapshots" do
    %w[
      seq_scan_simple
      seq_scan_large_analyzed
      index_scan
      hash_join
      nested_loop
      sort_external
      aggregate
      bitmap_heap_scan
      cte
    ].each do |fixture|
      it "matches the snapshot for #{fixture}" do
        expect(render(fixture)).to eq(snapshot(fixture))
      end
    end
  end

  describe "header" do
    it "omits the Query line when no expression is given" do
      tree = Benedictus::Plan::Parser.parse(fixture_plan("seq_scan_simple"))
      out = described_class.new(tree, color: false).render

      expect(out).not_to include("Query:")
      expect(out).to include("Total cost: 155.00")
    end

    it "omits Execution time when the plan was not analyzed" do
      out = render("seq_scan_simple")

      expect(out).not_to include("Execution time:")
    end
  end

  describe "warnings" do
    it "renders warnings under the affected node with ⚠ glyph" do
      tree = Benedictus::Plan::Parser.parse(fixture_plan("seq_scan_simple"))
      warning_struct = Struct.new(:severity, :code, :message, :suggestion)
      tree.root.warnings << warning_struct.new(
        :critical, :seq_scan, "Sequential scan on a large table", "Add an index on `active`"
      )

      out = described_class.new(tree, color: false).render

      expect(out).to include("⚠  Sequential scan on a large table")
      expect(out).to include("Add an index on `active`")
    end
  end

  describe "color handling" do
    it "honors NO_COLOR when set" do
      tree = Benedictus::Plan::Parser.parse(fixture_plan("seq_scan_simple"))
      original = ENV.fetch("NO_COLOR", nil)
      ENV["NO_COLOR"] = "1"

      out = described_class.new(tree, color: true).render

      expect(out).not_to match(/\e\[/)
    ensure
      ENV["NO_COLOR"] = original
    end

    it "emits ANSI escapes when color is enabled and NO_COLOR is unset" do
      tree = Benedictus::Plan::Parser.parse(fixture_plan("seq_scan_simple"))
      original = ENV.fetch("NO_COLOR", nil)
      ENV["NO_COLOR"] = nil

      out = described_class.new(tree, color: true).render

      expect(out).to match(/\e\[/)
    ensure
      ENV["NO_COLOR"] = original
    end

    it "auto-detects color off when stdout is not a TTY" do
      tree = Benedictus::Plan::Parser.parse(fixture_plan("seq_scan_simple"))
      original = ENV.fetch("NO_COLOR", nil)
      ENV["NO_COLOR"] = nil

      io  = StringIO.new
      out = described_class.new(tree, output: io).render

      expect(out).not_to match(/\e\[/)
    ensure
      ENV["NO_COLOR"] = original
    end
  end

  describe "metric formatting" do
    it "formats actual_loops with thousands separator when > 1" do
      out = render("nested_loop")

      expect(out).to include("loops=50,000")
    end

    it "uses .2f for ms < 100 and .1f for ms >= 100" do
      out = render("seq_scan_large_analyzed")

      expect(out).to include("actual=389.2 ms")
      expect(out).to include("Execution time: 410.5 ms")
      expect(out).to include("Planning: 0.89 ms")
    end

    describe "format_rows (review fix)" do
      let(:tree) { Benedictus::Plan::Parser.parse(fixture_plan("seq_scan_simple")) }
      let(:renderer) { described_class.new(tree, color: false) }

      it "preserves the sign for negative row counts" do
        expect(renderer.send(:format_rows, -12_345)).to eq("-12,345")
      end

      it "truncates floats to integer rows" do
        expect(renderer.send(:format_rows, 1500.5)).to eq("1,500")
      end

      it "renders zero" do
        expect(renderer.send(:format_rows, 0)).to eq("0")
      end

      it "returns ? for nil" do
        expect(renderer.send(:format_rows, nil)).to eq("?")
      end
    end
  end
end

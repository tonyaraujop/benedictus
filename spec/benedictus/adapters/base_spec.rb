# frozen_string_literal: true

RSpec.describe Benedictus::Adapters::Base do
  let(:relation) { double("relation") }
  let(:adapter) { described_class.new(relation) }

  describe "#execute_explain" do
    it "raises NotImplementedError" do
      expect { adapter.execute_explain(double, {}) }
        .to raise_error(NotImplementedError, /must implement #execute_explain/)
    end
  end

  describe "#parse_explain" do
    it "raises NotImplementedError" do
      expect { adapter.parse_explain("result") }
        .to raise_error(NotImplementedError, /must implement #parse_explain/)
    end
  end

  describe "#normalize_node" do
    it "raises NotImplementedError" do
      expect { adapter.normalize_node({}) }
        .to raise_error(NotImplementedError, /must implement #normalize_node/)
    end
  end

  describe "#capabilities" do
    it "raises NotImplementedError" do
      expect { adapter.capabilities }
        .to raise_error(NotImplementedError, /must implement #capabilities/)
    end
  end

  describe "#supported_heuristics" do
    it "raises NotImplementedError" do
      expect { adapter.supported_heuristics }
        .to raise_error(NotImplementedError, /must implement #supported_heuristics/)
    end
  end

  describe "capability helper methods" do
    before do
      allow(adapter).to receive(:capabilities).and_return(
        analyze: true,
        buffers: false,
        costs: true,
        timing: false,
        json_format: true
      )
    end

    it "#supports_analyze? returns capabilities[:analyze]" do
      expect(adapter.supports_analyze?).to be true
    end

    it "#supports_buffers? returns capabilities[:buffers]" do
      expect(adapter.supports_buffers?).to be false
    end

    it "#supports_costs? returns capabilities[:costs]" do
      expect(adapter.supports_costs?).to be true
    end

    it "#supports_timing? returns capabilities[:timing]" do
      expect(adapter.supports_timing?).to be false
    end

    it "#supports_json_format? returns capabilities[:json_format]" do
      expect(adapter.supports_json_format?).to be true
    end
  end

  describe "#database_name" do
    it "extracts database name from class name" do
      stub_const("Benedictus::Adapters::PostgresqlAdapter", Class.new(described_class))
      adapter = Benedictus::Adapters::PostgresqlAdapter.new(double("relation"))
      expect(adapter.database_name).to eq("Postgresql")
    end
  end
end

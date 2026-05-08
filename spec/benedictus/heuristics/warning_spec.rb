# frozen_string_literal: true

RSpec.describe Benedictus::Heuristics::Warning do
  it "exposes severity, code, message, suggestion as readers" do
    w = described_class.new(severity: :info, code: :foo, message: "msg", suggestion: "sug")

    expect(w.severity).to eq(:info)
    expect(w.code).to eq(:foo)
    expect(w.message).to eq("msg")
    expect(w.suggestion).to eq("sug")
  end

  it "raises ArgumentError on an unknown severity" do
    expect do
      described_class.new(severity: :ohno, code: :x, message: "x")
    end.to raise_error(ArgumentError, /severity/)
  end

  it "allows nil suggestion" do
    expect(described_class.new(severity: :warning, code: :x, message: "x").suggestion).to be_nil
  end
end

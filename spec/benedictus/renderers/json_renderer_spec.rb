# frozen_string_literal: true

RSpec.describe Benedictus::Renderers::JsonRenderer do
  it "pretty-prints the parsed plan data" do
    plan = fixture_plan("seq_scan_simple")
    output = described_class.new(plan).render

    expect(output).to start_with("[\n")
    expect(output).to include("\"Node Type\": \"Seq Scan\"")
    expect(JSON.parse(output)).to eq(plan)
  end
end

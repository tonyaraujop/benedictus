# frozen_string_literal: true

RSpec.describe Benedictus::Renderers::RawRenderer do
  it "joins single-column rows verbatim with newlines" do
    result = Struct.new(:rows).new([
                                     ["Seq Scan on users  (cost=0.00..155.00 rows=1500 width=64)"],
                                     ["  Filter: (active = true)"]
                                   ])
    expect(described_class.new(result).render).to eq(
      "Seq Scan on users  (cost=0.00..155.00 rows=1500 width=64)\n  Filter: (active = true)"
    )
  end

  it "accepts a plain array as input" do
    expect(described_class.new(["a", "b"]).render).to eq("a\nb")
  end
end

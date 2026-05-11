# frozen_string_literal: true

RSpec.describe Benedictus::Heuristics::ExternalSort do
  def sort_node(method:, used: nil, type: nil)
    Benedictus::Plan::Node.new({
                                 "Node Type" => "Sort",
                                 "Sort Method" => method,
                                 "Sort Space Used" => used,
                                 "Sort Space Type" => type
                               })
  end

  it "fires on Sort Method including 'external'" do
    warnings = described_class.apply(sort_node(method: "external merge", used: 22_120, type: "Disk"))

    expect(warnings.length).to eq(1)
    expect(warnings.first.severity).to eq(:critical)
    expect(warnings.first.code).to eq(:external_sort)
    expect(warnings.first.message).to include("external merge")
    expect(warnings.first.message).to include("22120")
    expect(warnings.first.message).to include("Disk")
  end

  it "does not fire on quicksort" do
    expect(described_class.apply(sort_node(method: "quicksort"))).to be_empty
  end

  it "does not fire on non-Sort nodes" do
    n = Benedictus::Plan::Node.new({ "Node Type" => "Seq Scan", "Sort Method" => "external merge" })
    expect(described_class.apply(n)).to be_empty
  end

  it "still fires when sort_space_used is missing" do
    warnings = described_class.apply(sort_node(method: "external sort"))
    expect(warnings).not_to be_empty
  end
end

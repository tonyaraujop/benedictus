# frozen_string_literal: true

RSpec.describe Benedictus::Heuristics::Base do
  it "raises NotImplementedError when a subclass forgets to override #apply" do
    forgetful = Class.new(described_class)
    expect { forgetful.new.apply(double("Plan::Node")) }
      .to raise_error(NotImplementedError, /apply/)
  end

  it "delegates the class-level .apply to a fresh instance" do
    klass = Class.new(described_class) do
      def apply(node)
        [node]
      end
    end

    expect(klass.apply(:n)).to eq([:n])
  end
end

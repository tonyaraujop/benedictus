# frozen_string_literal: true

RSpec.describe Benedictus::Color do
  describe "with color enabled" do
    let(:c) { described_class.new(enabled: true) }

    it "wraps red" do
      expect(c.red("oops")).to eq("\e[31moops\e[0m")
    end

    it "wraps yellow / green / cyan / blue / dim / italic / bold" do
      expect(c.yellow("y")).to eq("\e[33my\e[0m")
      expect(c.green("g")).to  eq("\e[32mg\e[0m")
      expect(c.cyan("c")).to   eq("\e[36mc\e[0m")
      expect(c.blue("b")).to   eq("\e[34mb\e[0m")
      expect(c.dim("d")).to    eq("\e[2md\e[0m")
      expect(c.italic("i")).to eq("\e[3mi\e[0m")
      expect(c.bold("B")).to   eq("\e[1mB\e[0m")
    end

    it "chains: red.bold combines codes in declaration order" do
      expect(c.red.bold("RB")).to eq("\e[31;1mRB\e[0m")
    end

    it "chains: yellow.bold and green.bold" do
      expect(c.yellow.bold("YB")).to eq("\e[33;1mYB\e[0m")
      expect(c.green.bold("GB")).to  eq("\e[32;1mGB\e[0m")
    end

    it "returns a Decorator when called without text" do
      expect(c.red).to be_a(described_class::Decorator)
    end

    it "supports three-deep chains" do
      expect(c.red.bold.italic("x")).to eq("\e[31;1;3mx\e[0m")
    end
  end

  describe "with color disabled" do
    let(:c) { described_class.new(enabled: false) }

    it "returns the text unchanged for direct calls" do
      expect(c.red("oops")).to eq("oops")
      expect(c.bold("hi")).to eq("hi")
    end

    it "returns the text unchanged for chained calls" do
      expect(c.red.bold("x")).to eq("x")
      expect(c.yellow.bold.italic("x")).to eq("x")
    end
  end
end

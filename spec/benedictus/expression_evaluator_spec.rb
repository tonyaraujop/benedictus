# frozen_string_literal: true

RSpec.describe Benedictus::ExpressionEvaluator do
  describe ".call" do
    it "evaluates a simple expression in TOPLEVEL_BINDING" do
      expect(described_class.call("1 + 2")).to eq(3)
    end

    it "wraps NameError into EvaluationError" do
      expect { described_class.call("ThisConstantDoesNotExist123") }
        .to raise_error(Benedictus::EvaluationError, /NameError/)
    end

    it "wraps SyntaxError into EvaluationError" do
      expect { described_class.call("def foo(") }
        .to raise_error(Benedictus::EvaluationError, /SyntaxError/)
    end

    it "raises EvaluationError on an empty expression" do
      expect { described_class.call("") }
        .to raise_error(Benedictus::EvaluationError, /empty/i)
      expect { described_class.call("  \n ") }
        .to raise_error(Benedictus::EvaluationError, /empty/i)
    end

    it "evaluates expressions that reference top-level constants" do
      stub_const("DemoConst", 42)
      expect(described_class.call("DemoConst")).to eq(42)
    end
  end
end

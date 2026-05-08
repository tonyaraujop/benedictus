# frozen_string_literal: true

module Benedictus
  class ExpressionEvaluator
    EVAL_ERRORS = [NameError, NoMethodError, SyntaxError, LoadError, ArgumentError, TypeError].freeze

    def self.call(expression)
      new(expression).call
    end

    def initialize(expression)
      @expression = expression
    end

    def call
      raise Benedictus::EvaluationError, "Expression is empty" if @expression.to_s.strip.empty?

      eval(@expression, TOPLEVEL_BINDING, "(benedictus)") # rubocop:disable Security/Eval
    rescue *EVAL_ERRORS => e
      raise Benedictus::EvaluationError,
            "Failed to evaluate expression `#{@expression}`: #{e.class}: #{e.message}"
    end
  end
end

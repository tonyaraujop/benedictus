# frozen_string_literal: true

module Benedictus
  module Heuristics
    class RowEstimateDrift < Base
      DEFAULT_FACTOR = 10

      def self.config_key
        :drift_factor
      end

      def initialize(threshold: DEFAULT_FACTOR)
        super()
        @factor = threshold
      end

      def apply(node)
        return [] unless node.actual_rows && node.plan_rows
        return [] if node.actual_rows.zero? && node.plan_rows.zero?

        actual = node.actual_rows
        plan   = [node.plan_rows, 1].max
        ratio  = [actual.to_f / plan, plan.to_f / [actual, 1].max].max

        return [] if ratio < @factor

        relation = node.relation_name
        suggestion = relation ? "Run `ANALYZE #{relation}` to refresh planner statistics." : nil

        [
          warning(
            severity: :warning,
            code: :row_estimate_drift,
            message: "Plan estimated #{plan} rows, actual was #{actual} (#{ratio.round(1)}x drift).",
            suggestion: suggestion
          )
        ]
      end
    end
  end
end

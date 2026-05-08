# frozen_string_literal: true

module Benedictus
  module Heuristics
    # Flags scan nodes whose per-row cost is anomalously high — usually
    # a sign that correlated subplans (or expensive filter functions) are
    # multiplying the work the scan does for every outer row.
    #
    # A normal Seq Scan tends to cost ~0.05 per row; anything above ~1.0 is
    # almost always doing something extra (a SubPlan running per row, a
    # SECURITY DEFINER UDF in a filter, etc.).
    class ExpensivePerRowScan < Base
      DEFAULT_THRESHOLD = 1.0
      SCAN_TYPES = ["Seq Scan", "Index Scan", "Index Only Scan", "Bitmap Heap Scan"].freeze

      def self.config_key
        :per_row_cost_threshold
      end

      def initialize(threshold: DEFAULT_THRESHOLD)
        super()
        @threshold = threshold
      end

      def apply(node)
        return [] unless SCAN_TYPES.include?(node.node_type)
        return [] unless node.plan_rows && node.plan_rows.positive?
        return [] unless node.total_cost && node.startup_cost

        per_row = (node.total_cost - node.startup_cost) / node.plan_rows.to_f
        return [] if per_row < @threshold

        subplans = subplan_children(node)

        [
          warning(
            severity: subplans.any? ? :critical : :warning,
            code: :expensive_per_row_scan,
            message: build_message(node, per_row, subplans),
            suggestion: build_suggestion(subplans)
          )
        ]
      end

      private

      def subplan_children(node)
        node.children.select { |c| c.parent_relationship == "SubPlan" || c.parent_relationship == "InitPlan" }
      end

      def build_message(node, per_row, subplans)
        target = node.relation_name || "unknown"
        base = "#{node.node_type} on #{target} costs #{format('%.2f', per_row)} per row over #{node.plan_rows} rows " \
               "(total #{format('%.2f', node.total_cost - node.startup_cost)})."
        return base if subplans.empty?

        names = subplans.filter_map(&:subplan_name).uniq
        suffix = names.empty? ? "#{subplans.size} correlated subplan(s)" : names.join(", ")
        "#{base} Driven by #{suffix}."
      end

      def build_suggestion(subplans)
        if subplans.any?
          "Correlated subplans run once per outer row. Consider rewriting as a JOIN, LATERAL, or window function."
        else
          "Heavy per-row processing — check the filter for expensive function calls."
        end
      end
    end
  end
end

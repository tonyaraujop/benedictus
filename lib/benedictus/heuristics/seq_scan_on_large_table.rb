# frozen_string_literal: true

module Benedictus
  module Heuristics
    class SeqScanOnLargeTable < Base
      DEFAULT_THRESHOLD = 10_000

      def self.config_key
        :seq_scan_threshold
      end

      def initialize(threshold: DEFAULT_THRESHOLD)
        super()
        @threshold = threshold
      end

      def apply(node)
        return [] unless node.node_type == "Seq Scan"
        return [] unless node.plan_rows && node.plan_rows > @threshold

        relation = node.relation_name || "this table"
        rows     = node.plan_rows
        [
          warning(
            severity: :critical,
            code: :seq_scan_on_large_table,
            message: "Seq Scan on a table with ~#{rows.to_i} estimated rows",
            suggestion: "Consider adding an index that matches the filter on `#{relation}`."
          )
        ]
      end
    end
  end
end

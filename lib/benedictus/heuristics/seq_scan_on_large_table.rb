# frozen_string_literal: true

module Benedictus
  module Heuristics
    class SeqScanOnLargeTable < Base
      THRESHOLD = 10_000

      def apply(node)
        return [] unless node.node_type == "Seq Scan"
        return [] unless node.plan_rows && node.plan_rows > THRESHOLD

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

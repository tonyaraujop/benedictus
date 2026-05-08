# frozen_string_literal: true

module Benedictus
  module Heuristics
    class NestedLoopBlowup < Base
      DEFAULT_THRESHOLD = 10_000

      def self.config_key
        :nested_loop_threshold
      end

      def initialize(threshold: DEFAULT_THRESHOLD)
        super()
        @threshold = threshold
      end

      def apply(node)
        return [] unless node.node_type == "Nested Loop"

        inner = node.children.find { |c| c.parent_relationship == "Inner" } || node.children.last
        return [] unless inner&.actual_loops && inner.actual_loops > @threshold

        [
          warning(
            severity: :warning,
            code: :nested_loop_blowup,
            message: "Nested Loop drove #{inner.actual_loops} iterations on the inner side.",
            suggestion: "Consider a Hash Join or Merge Join — try increasing `work_mem` or rewriting the join."
          )
        ]
      end
    end
  end
end

# frozen_string_literal: true

module Benedictus
  module Heuristics
    class ExternalSort < Base
      def initialize(**)
        super()
      end

      def apply(node)
        return [] unless node.node_type == "Sort"
        return [] unless node.sort_method.to_s.include?("external")

        space = if node.sort_space_used
                  " (#{node.sort_space_used} kB on #{node.sort_space_type || 'disk'})"
                else
                  ""
                end

        [
          warning(
            severity: :critical,
            code: :external_sort,
            message: "Sort spilled to disk via `#{node.sort_method}`#{space}.",
            suggestion: "Increase `work_mem` or add an index that already orders the data."
          )
        ]
      end
    end
  end
end

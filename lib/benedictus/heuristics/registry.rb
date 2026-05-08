# frozen_string_literal: true

module Benedictus
  module Heuristics
    class Registry
      DEFAULT = [
        SeqScanOnLargeTable,
        RowEstimateDrift,
        ExternalSort,
        NestedLoopBlowup
      ].freeze

      def initialize(heuristics = DEFAULT)
        @heuristics = heuristics
      end

      def annotate(tree)
        tree.each_node do |node|
          @heuristics.each do |heuristic|
            node.warnings.concat(heuristic.apply(node))
          end
        end
        tree
      end

      def self.annotate(tree)
        new.annotate(tree)
      end
    end
  end
end

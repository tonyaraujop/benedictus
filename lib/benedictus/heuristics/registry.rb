# frozen_string_literal: true

module Benedictus
  module Heuristics
    class Registry
      DEFAULT_HEURISTICS = [
        SeqScanOnLargeTable,
        RowEstimateDrift,
        ExternalSort,
        NestedLoopBlowup,
        ExpensivePerRowScan
      ].freeze

      def initialize(heuristics = nil, config: {})
        source = heuristics || DEFAULT_HEURISTICS
        @heuristics = source.map { |h| instantiate(h, config) }
      end

      def annotate(tree)
        tree.each_node do |node|
          @heuristics.each do |heuristic|
            node.warnings.concat(heuristic.apply(node))
          end
        end
        tree
      end

      def self.annotate(tree, config: {})
        new(config: config).annotate(tree)
      end

      private

      def instantiate(heuristic, config)
        return heuristic unless heuristic.is_a?(Class)

        if heuristic.respond_to?(:config_key) && config.key?(key = heuristic.config_key)
          heuristic.new(threshold: config[key])
        else
          heuristic.new
        end
      end
    end
  end
end

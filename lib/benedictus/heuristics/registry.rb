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

      def initialize(heuristics = nil, config: {}, adapter: nil)
        source = heuristics || DEFAULT_HEURISTICS
        source = filter_by_adapter(source, adapter) if adapter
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

      def self.annotate(tree, config: {}, adapter: nil)
        new(config: config, adapter: adapter).annotate(tree)
      end

      private

      def filter_by_adapter(heuristics, adapter)
        supported = adapter.supported_heuristics
        heuristics.select { |h| supported.include?(h) }
      end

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

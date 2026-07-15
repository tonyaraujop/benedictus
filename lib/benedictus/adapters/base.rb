# frozen_string_literal: true

module Benedictus
  module Adapters
    class Base
      attr_reader :relation

      def initialize(relation)
        @relation = relation
      end

      def execute_explain(relation, options)
        raise NotImplementedError, "#{self.class} must implement #execute_explain"
      end

      def parse_explain(raw_result)
        raise NotImplementedError, "#{self.class} must implement #parse_explain"
      end

      def normalize_node(raw_node_data)
        raise NotImplementedError, "#{self.class} must implement #normalize_node"
      end

      def capabilities
        raise NotImplementedError, "#{self.class} must implement #capabilities"
      end

      def supported_heuristics
        raise NotImplementedError, "#{self.class} must implement #supported_heuristics"
      end

      def supports_analyze?
        capabilities[:analyze]
      end

      def supports_buffers?
        capabilities[:buffers]
      end

      def supports_costs?
        capabilities[:costs]
      end

      def supports_timing?
        capabilities[:timing]
      end

      def supports_json_format?
        capabilities[:json_format]
      end

      def database_name
        self.class.name.split("::").last.sub("Adapter", "")
      end
    end
  end
end

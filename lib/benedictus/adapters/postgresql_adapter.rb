# frozen_string_literal: true

require_relative "base"

module Benedictus
  module Adapters
    class PostgresqlAdapter < Base
      def execute_explain(options)
        sql = relation.to_sql
        explain_sql = "EXPLAIN (#{options_string(options)}) #{sql}"

        result = relation.klass.connection.exec_query(explain_sql)

        return result if options[:format] != "JSON"

        payload = extract_json_payload(result)
        JSON.parse(payload)
      end

      def parse_explain(raw_result)
        raw_result
      end

      def normalize_node(raw_node_data)
        raw_node_data
      end

      def capabilities
        {
          json_format: true,
          costs: true,
          analyze: true,
          buffers: true,
          timing: true,
          actual_rows: true
        }
      end

      def supported_heuristics
        [
          Benedictus::Heuristics::SeqScanOnLargeTable,
          Benedictus::Heuristics::RowEstimateDrift,
          Benedictus::Heuristics::ExternalSort,
          Benedictus::Heuristics::NestedLoopBlowup,
          Benedictus::Heuristics::ExpensivePerRowScan
        ]
      end

      private

      def options_string(options)
        opts = []
        opts << "ANALYZE" if options[:analyze]
        opts << "BUFFERS" if options[:buffers] && options[:analyze]
        opts << "VERBOSE" if options[:verbose]
        opts << "FORMAT #{options[:format]}"
        opts.join(", ")
      end

      def extract_json_payload(result)
        rows = result.respond_to?(:rows) ? result.rows : result
        first = Array(rows).first
        first = first.first if first.is_a?(Array)
        first
      end
    end
  end
end

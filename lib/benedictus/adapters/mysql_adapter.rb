# frozen_string_literal: true

require_relative "base"

module Benedictus
  module Adapters
    class MysqlAdapter < Base
      def execute_explain(options)
        sql = relation.to_sql

        # MySQL supports ANALYZE but it executes the query (no rollback possible)
        # This should only be called when --force-analyze is used
        if options[:analyze]
          check_analyze_support!
          explain_sql = "EXPLAIN ANALYZE FORMAT=JSON #{sql}"
        else
          explain_sql = "EXPLAIN FORMAT=JSON #{sql}"
        end

        result = relation.klass.connection.exec_query(explain_sql)
        payload = extract_json_payload(result)
        mysql_json = JSON.parse(payload)

        # Transform MySQL format to PostgreSQL format
        parse_explain(mysql_json)
      end

      def parse_explain(raw_result)
        # MySQL returns {"query_block": {...}} instead of [{"Plan": {...}}]
        # Transform to PostgreSQL-like structure
        query_block = raw_result["query_block"]

        return raw_result unless query_block

        # Convert to PostgreSQL envelope format
        plan_tree = build_plan_from_query_block(query_block)

        [{
          "Plan" => plan_tree,
          "Planning Time" => nil,
          "Execution Time" => nil,
          "Triggers" => []
        }]
      end

      def normalize_node(raw_node_data)
        # MySQL nodes are already normalized by parse_explain
        # This method is called by the parser for consistency
        raw_node_data
      end

      def capabilities
        {
          json_format: true,
          costs: true,
          analyze: false, # Disabled by default - requires --force-analyze
          buffers: false,
          timing: false,
          actual_rows: false
        }
      end

      def supported_heuristics
        [
          Benedictus::Heuristics::SeqScanOnLargeTable,
          Benedictus::Heuristics::RowEstimateDrift
        ]
      end

      private

      def extract_json_payload(result)
        rows = result.respond_to?(:rows) ? result.rows : result
        first = Array(rows).first
        first = first.first if first.is_a?(Array)
        first
      end

      def build_plan_from_query_block(query_block)
        if query_block["table"]
          # Single table query
          table_to_plan_node(query_block["table"])
        elsif query_block["nested_loop"]
          # Join query
          nested_loop_to_plan_node(query_block["nested_loop"])
        elsif query_block["ordering_operation"]
          # Sort operation
          ordering_to_plan_node(query_block["ordering_operation"])
        elsif query_block["grouping_operation"]
          # Aggregate operation
          grouping_to_plan_node(query_block["grouping_operation"])
        else
          # Fallback
          {
            "Node Type" => "Unknown",
            "Startup Cost" => 0.0,
            "Total Cost" => extract_cost(query_block["cost_info"]),
            "Plan Rows" => 0,
            "Plan Width" => 0
          }
        end
      end

      def table_to_plan_node(table)
        cost_info = table["cost_info"] || {}

        {
          "Node Type" => access_type_to_node_type(table["access_type"]),
          "Relation Name" => table["table_name"],
          "Alias" => table["table_name"],
          "Index Name" => table["key"],
          "Startup Cost" => 0.0,
          "Total Cost" => extract_cost(cost_info),
          "Plan Rows" => table["rows_examined_per_scan"] || 0,
          "Plan Width" => 0,
          "Filter" => table["attached_condition"]
        }.compact
      end

      def nested_loop_to_plan_node(nested_loop)
        # MySQL nested_loop is an array of tables
        children = nested_loop.map do |item|
          if item["table"]
            table_to_plan_node(item["table"])
          else
            build_plan_from_query_block(item)
          end
        end

        # Calculate combined cost
        total_cost = children.sum { |child| child["Total Cost"] || 0.0 }

        {
          "Node Type" => "Nested Loop",
          "Join Type" => "Inner",
          "Startup Cost" => 0.0,
          "Total Cost" => total_cost,
          "Plan Rows" => children.last&.dig("Plan Rows") || 0,
          "Plan Width" => 0,
          "Plans" => children
        }
      end

      def ordering_to_plan_node(ordering_op)
        # Handle ORDER BY
        child = if ordering_op["table"]
                  table_to_plan_node(ordering_op["table"])
                elsif ordering_op["query_block"]
                  build_plan_from_query_block(ordering_op["query_block"])
                end

        cost_info = ordering_op["cost_info"] || {}

        {
          "Node Type" => "Sort",
          "Startup Cost" => 0.0,
          "Total Cost" => extract_cost(cost_info),
          "Plan Rows" => child&.dig("Plan Rows") || 0,
          "Plan Width" => 0,
          "Plans" => child ? [child] : []
        }
      end

      def grouping_to_plan_node(grouping_op)
        # Handle GROUP BY
        child = if grouping_op["table"]
                  table_to_plan_node(grouping_op["table"])
                elsif grouping_op["nested_loop"]
                  nested_loop_to_plan_node(grouping_op["nested_loop"])
                end

        cost_info = grouping_op["cost_info"] || {}

        {
          "Node Type" => "Aggregate",
          "Strategy" => "Plain",
          "Startup Cost" => 0.0,
          "Total Cost" => extract_cost(cost_info),
          "Plan Rows" => child&.dig("Plan Rows") || 0,
          "Plan Width" => 0,
          "Plans" => child ? [child] : []
        }
      end

      def access_type_to_node_type(access_type)
        case access_type
        when "ALL"
          "Seq Scan"
        when "index", "ref", "eq_ref", "const", "range", "fulltext"
          "Index Scan"
        when "index_merge"
          "Bitmap Heap Scan"
        else # rubocop:disable Lint/DuplicateBranch
          "Seq Scan"
        end
      end

      def extract_cost(cost_info)
        return 0.0 unless cost_info

        # MySQL has read_cost + eval_cost
        read_cost = cost_info["read_cost"].to_f
        eval_cost = cost_info["eval_cost"].to_f

        read_cost + eval_cost
      end

      def check_analyze_support!
        # MySQL 8.0.18+ supports EXPLAIN ANALYZE
        version = mysql_version
        major, minor, patch = version

        # Check version: >= 8.0.18
        version_sufficient = (major > 8) ||
                             (major == 8 && minor.positive?) ||
                             (major == 8 && minor.zero? && patch >= 18)

        return if version_sufficient

        raise Benedictus::UnsupportedDatabaseError,
              "MySQL ANALYZE requires MySQL >= 8.0.18 (current: #{version.join(".")})"
      end

      def mysql_version
        version_string = relation.klass.connection.select_value("SELECT VERSION()")
        # Parse version like "8.0.32-ubuntu" or "5.7.40"
        version_string.split(/[.-]/).first(3).map(&:to_i)
      rescue StandardError
        # If we can't detect version, assume old version (safe default)
        [5, 7, 0]
      end
    end
  end
end

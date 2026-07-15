# frozen_string_literal: true

require_relative "base"

module Benedictus
  module Adapters
    class SqliteAdapter < Base
      def execute_explain(_options)
        sql = relation.to_sql
        explain_sql = "EXPLAIN QUERY PLAN #{sql}"

        result = relation.klass.connection.exec_query(explain_sql)
        extract_text_output(result)
      end

      def parse_explain(raw_result)
        # SQLite returns text output, need to parse into tree structure
        nodes = parse_text_to_nodes(raw_result)

        # Build tree from id/parent relationships
        root_nodes = nodes.select { |n| n[:parent].zero? }

        # If multiple root nodes (e.g., join), wrap in a parent
        plan_tree = if root_nodes.size > 1
                      {
                        "Node Type" => "Nested Loop",
                        "Startup Cost" => 0.0,
                        "Total Cost" => 0.0,
                        "Plan Rows" => 0,
                        "Plan Width" => 0,
                        "Plans" => root_nodes.map { |n| build_node_tree(n, nodes) }
                      }
                    else
                      build_node_tree(root_nodes.first, nodes)
                    end

        # Convert to PostgreSQL envelope format
        [{
          "Plan" => plan_tree,
          "Planning Time" => nil,
          "Execution Time" => nil,
          "Triggers" => []
        }]
      end

      def normalize_node(raw_node_data)
        # SQLite nodes are already normalized by parse_explain
        raw_node_data
      end

      def capabilities
        {
          json_format: false,
          costs: false,
          analyze: false,
          buffers: false,
          timing: false,
          actual_rows: false
        }
      end

      def supported_heuristics
        [
          Benedictus::Heuristics::SeqScanOnLargeTable
        ]
      end

      private

      def extract_text_output(result)
        # SQLite returns rows like: [[id, parent, notused, detail], ...]
        rows = result.respond_to?(:rows) ? result.rows : result
        rows = Array(rows)

        # Convert to text format "id|parent|notused|detail"
        rows.map { |row| row.join("|") }.join("\n")
      end

      def parse_text_to_nodes(text)
        lines = text.split("\n").reject(&:empty?)

        lines.map do |line|
          parts = line.split("|")
          next unless parts.size >= 4

          {
            id: parts[0].to_i,
            parent: parts[1].to_i,
            detail: parts[3]
          }
        end.compact
      end

      def build_node_tree(node, all_nodes)
        return nil unless node

        # Find children of this node
        children = all_nodes.select { |n| n[:parent] == node[:id] }
        child_plans = children.map { |child| build_node_tree(child, all_nodes) }.compact

        # Parse detail to extract operation info
        operation = parse_detail(node[:detail])

        {
          "Node Type" => operation[:node_type],
          "Relation Name" => operation[:table_name],
          "Index Name" => operation[:index_name],
          "Startup Cost" => 0.0,
          "Total Cost" => 0.0,
          "Plan Rows" => 0,
          "Plan Width" => 0,
          "Plans" => child_plans
        }.compact.tap { |h| h.delete("Plans") if h["Plans"].empty? }
      end

      def parse_detail(detail)
        operation = {}

        case detail
        when /^SCAN TABLE (\w+)/
          operation[:node_type] = "Seq Scan"
          operation[:table_name] = ::Regexp.last_match(1)

        when /^SEARCH TABLE (\w+) USING INDEX ([^\s(]+)/
          operation[:node_type] = "Index Scan"
          operation[:table_name] = ::Regexp.last_match(1)
          operation[:index_name] = ::Regexp.last_match(2)

        when /^SEARCH TABLE (\w+) USING INTEGER PRIMARY KEY/
          operation[:node_type] = "Index Scan"
          operation[:table_name] = ::Regexp.last_match(1)
          operation[:index_name] = "PRIMARY"

        when /^USE TEMP B-TREE FOR ORDER BY/
          operation[:node_type] = "Sort"

        when /^USE TEMP B-TREE FOR GROUP BY/
          operation[:node_type] = "Aggregate"

        when /^EXECUTE CORRELATED SCALAR SUBQUERY/
          operation[:node_type] = "Subquery Scan"

        when /^CO-ROUTINE/
          operation[:node_type] = "CTE Scan"

        else
          # Fallback for unknown operations
          operation[:node_type] = "Unknown"
        end

        operation
      end
    end
  end
end

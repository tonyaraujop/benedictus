# frozen_string_literal: true

module Benedictus
  module Plan
    class Node
      attr_reader :node_type, :relation_name, :alias_name, :index_name,
                  :startup_cost, :total_cost,
                  :plan_rows, :plan_width,
                  :actual_startup_time, :actual_total_time,
                  :actual_rows, :actual_loops,
                  :filter, :index_cond, :join_filter, :hash_cond, :recheck_cond,
                  :sort_method, :sort_key, :sort_space_type, :sort_space_used,
                  :join_type, :strategy, :parent_relationship, :subplan_name,
                  :children, :attrs

      attr_accessor :warnings

      # rubocop:disable Metrics/MethodLength
      def initialize(raw, children: [])
        @raw                = raw
        @node_type          = raw["Node Type"]
        @relation_name      = raw["Relation Name"]
        @alias_name         = raw["Alias"]
        @index_name         = raw["Index Name"]
        @startup_cost       = raw["Startup Cost"]
        @total_cost         = raw["Total Cost"]
        @plan_rows          = raw["Plan Rows"]
        @plan_width         = raw["Plan Width"]
        @actual_startup_time = raw["Actual Startup Time"]
        @actual_total_time  = raw["Actual Total Time"]
        @actual_rows        = raw["Actual Rows"]
        @actual_loops       = raw["Actual Loops"]
        @filter             = raw["Filter"]
        @index_cond         = raw["Index Cond"]
        @join_filter        = raw["Join Filter"]
        @hash_cond          = raw["Hash Cond"]
        @recheck_cond       = raw["Recheck Cond"]
        @sort_method        = raw["Sort Method"]
        @sort_key           = raw["Sort Key"]
        @sort_space_type    = raw["Sort Space Type"]
        @sort_space_used    = raw["Sort Space Used"]
        @join_type          = raw["Join Type"]
        @strategy           = raw["Strategy"]
        @parent_relationship = raw["Parent Relationship"]
        @subplan_name       = raw["Subplan Name"]
        @children           = children
        @attrs              = raw.reject { |k, _| RECOGNIZED_KEYS.include?(k) || k == "Plans" }
        @warnings           = []
      end
      # rubocop:enable Metrics/MethodLength

      def analyzed?
        !actual_total_time.nil?
      end

      def leaf?
        children.empty?
      end

      def target
        return alias_name if alias_name && relation_name && alias_name != relation_name

        relation_name
      end

      RECOGNIZED_KEYS = [
        "Node Type", "Relation Name", "Alias", "Index Name",
        "Startup Cost", "Total Cost", "Plan Rows", "Plan Width",
        "Actual Startup Time", "Actual Total Time",
        "Actual Rows", "Actual Loops",
        "Filter", "Index Cond", "Join Filter", "Hash Cond", "Recheck Cond",
        "Sort Method", "Sort Key", "Sort Space Type", "Sort Space Used",
        "Join Type", "Strategy", "Parent Relationship", "Subplan Name"
      ].freeze
    end
  end
end

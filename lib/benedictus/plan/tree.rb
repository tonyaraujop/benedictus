# frozen_string_literal: true

module Benedictus
  module Plan
    class Tree
      attr_reader :root, :planning_time, :execution_time, :triggers, :raw

      def initialize(root, planning_time: nil, execution_time: nil, triggers: [], raw: nil)
        @root           = root
        @planning_time  = planning_time
        @execution_time = execution_time
        @triggers       = triggers
        @raw            = raw
      end

      def each_node(&block)
        return enum_for(:each_node) unless block

        traverse(root, &block)
      end

      def total_cost
        root.total_cost
      end

      def total_time
        return execution_time if execution_time

        root.actual_total_time
      end

      def analyzed?
        root.analyzed?
      end

      def total_rows
        root.actual_rows || root.plan_rows
      end

      def warnings
        each_node.flat_map(&:warnings)
      end

      private

      def traverse(node, &block)
        block.call(node)
        node.children.each { |child| traverse(child, &block) }
      end
    end
  end
end

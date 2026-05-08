# frozen_string_literal: true

require "pastel"

module Benedictus
  module Renderers
    class TreeRenderer
      BRANCH_LAST   = "└─ "
      BRANCH_MID    = "├─ "
      CONTINUE_BAR  = "│  "
      CONTINUE_GAP  = "   "
      WARNING_GLYPH = "⚠"

      def initialize(tree, expression: nil, color: nil, sql: nil, footer: nil, output: $stdout)
        @tree       = tree
        @expression = expression
        @sql        = sql
        @footer     = footer
        @output     = output
        @pastel     = Pastel.new(enabled: color_enabled?(color))
      end

      def render
        [
          render_header,
          render_sql,
          render_tree,
          render_footer
        ].compact.reject(&:empty?).join("\n\n")
      end

      private

      attr_reader :tree, :expression, :pastel

      def color_enabled?(explicit)
        return false if ENV["NO_COLOR"] && !ENV["NO_COLOR"].empty?
        return explicit unless explicit.nil?

        @output.respond_to?(:tty?) && @output.tty?
      end

      def render_header
        lines = []
        lines << "#{pastel.bold('Query:')} #{expression}" if expression
        lines << header_summary_line
        lines.join("\n")
      end

      def header_summary_line
        parts = []
        parts << "Total cost: #{format_cost(tree.total_cost)}"
        parts << "Execution time: #{format_ms(tree.execution_time)}" if tree.execution_time
        parts << "Planning: #{format_ms(tree.planning_time)}" if tree.planning_time
        parts << "Rows: #{format_rows(tree.total_rows)}" if tree.total_rows
        pastel.bold(parts.join("    "))
      end

      def render_sql
        return nil unless @sql

        ["#{pastel.bold('SQL:')}", @sql].join("\n")
      end

      def render_footer
        @footer
      end

      def render_tree
        render_node(tree.root, "", true).join("\n")
      end

      def render_node(node, prefix, is_last)
        lines = []
        branch = is_last ? BRANCH_LAST : BRANCH_MID
        child_prefix = prefix + (is_last ? CONTINUE_GAP : CONTINUE_BAR)

        lines << "#{prefix}#{branch}#{node_label(node)}"
        decoration_lines(node).each { |line| lines << "#{child_prefix}#{line}" }
        warning_lines(node).each   { |line| lines << "#{child_prefix}#{line}" }

        last = node.children.length - 1
        node.children.each_with_index do |child, i|
          lines.concat(render_node(child, child_prefix, i == last))
        end

        lines
      end

      def node_label(node)
        "#{paint_node_type(node)}#{relation_suffix(node)} #{paint_metrics(node)}".rstrip
      end

      def paint_node_type(node)
        type = node.node_type.to_s
        case severity_for(node)
        when :critical then pastel.red.bold(type)
        when :warning  then pastel.yellow.bold(type)
        when :good     then pastel.green.bold(type)
        else                pastel.bold(type)
        end
      end

      def severity_for(node)
        return node.warnings.map(&:severity).min_by { |s| SEVERITY_ORDER[s] } if node.warnings.any?
        return :good if node.node_type =~ /\AIndex (Only )?Scan\z/

        :default
      end

      SEVERITY_ORDER = { critical: 0, warning: 1, info: 2, default: 3, good: 4 }.freeze

      def relation_suffix(node)
        case node.node_type
        when "Index Scan", "Index Only Scan", "Bitmap Index Scan"
          parts = []
          parts << "using #{node.index_name}" if node.index_name
          parts << "on #{node.target}" if node.target
          parts.empty? ? "" : " #{parts.join(' ')}"
        when "Seq Scan", "Bitmap Heap Scan"
          node.target ? " on #{node.target}" : ""
        else
          ""
        end
      end

      def paint_metrics(node)
        parts = []
        parts << "cost=#{format_cost(node.startup_cost)}..#{format_cost(node.total_cost)}"
        parts << "actual=#{format_ms(node.actual_total_time)}" if node.actual_total_time
        parts << "rows=#{format_rows(node.actual_rows || node.plan_rows)}"
        parts << "loops=#{format_rows(node.actual_loops)}" if node.actual_loops && node.actual_loops > 1
        pastel.dim("(#{parts.join('  ')})")
      end

      def decoration_lines(node)
        decorations = []
        decorations << "Hash Cond: #{node.hash_cond}"     if node.hash_cond
        decorations << "Index Cond: #{node.index_cond}"   if node.index_cond
        decorations << "Recheck Cond: #{node.recheck_cond}" if node.recheck_cond
        decorations << "Join Filter: #{node.join_filter}" if node.join_filter
        decorations << "Filter: #{node.filter}"           if node.filter
        if node.sort_key
          decorations << "Sort Key: #{Array(node.sort_key).join(', ')}"
        end
        if node.sort_method
          decorations << "Sort Method: #{node.sort_method}#{sort_space(node)}"
        end
        decorations.map { |d| pastel.dim(d) }
      end

      def sort_space(node)
        return "" unless node.sort_space_used

        " (#{node.sort_space_type}: #{node.sort_space_used} kB)"
      end

      def warning_lines(node)
        node.warnings.flat_map { |warning| paint_warning(warning) }
      end

      def paint_warning(warning)
        glyph = paint_glyph(warning.severity)
        head  = "#{glyph}  #{warning.message}"
        return [head] unless warning.suggestion

        [head, "   #{pastel.italic(warning.suggestion)}"]
      end

      def paint_glyph(severity)
        case severity
        when :critical then pastel.red.bold(WARNING_GLYPH)
        when :warning  then pastel.yellow(WARNING_GLYPH)
        else                pastel.cyan(WARNING_GLYPH)
        end
      end

      def format_cost(value)
        return "?" if value.nil?

        format("%.2f", value)
      end

      def format_ms(value)
        return "?" if value.nil?

        if value >= 100
          format("%.1f ms", value)
        else
          format("%.2f ms", value)
        end
      end

      def format_rows(value)
        return "?" if value.nil?

        n = value.to_i
        digits = n.abs.to_s.reverse.scan(/\d{1,3}/).join(",").reverse
        n.negative? ? "-#{digits}" : digits
      end
    end
  end
end

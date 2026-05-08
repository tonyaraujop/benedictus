# frozen_string_literal: true

module Benedictus
  class Runner
    ANALYZE_FOOTER = "Executed inside rolled-back transaction. " \
                     "Note: side effects of volatile Postgres functions " \
                     "(setval, pg_advisory_lock, pg_notify, dblink, …) are NOT reverted by ROLLBACK."

    def initialize(expression:, options: {}, output: $stdout, error: $stderr, skip_rails_load: false)
      @expression      = expression
      @options         = normalize_options(options)
      @output          = output
      @error           = error
      @skip_rails_load = skip_rails_load
    end

    def call
      warn_unused_buffers

      Benedictus::RailsLoader.load! unless @skip_rails_load

      value    = Benedictus::ExpressionEvaluator.call(@expression)
      relation = Benedictus::RelationResolver.call(value)
      sql      = relation.to_sql

      output_string =
        case @options[:format]
        when "tree" then render_tree(relation, sql)
        when "json" then render_json(relation)
        when "raw"  then render_raw(relation)
        else raise ArgumentError, "unknown format: #{@options[:format]}"
        end

      @output.puts(output_string)
    end

    private

    def normalize_options(options)
      h = options.respond_to?(:to_h) ? options.to_h : Hash[options]
      h = h.transform_keys { |k| k.to_s.tr("-", "_").to_sym }
      {
        analyze:  h.fetch(:analyze,  false),
        buffers:  h.fetch(:buffers,  false),
        verbose:  h.fetch(:verbose,  false),
        sql:      h.fetch(:sql,      false),
        format:   h.fetch(:format,   "tree"),
        no_color: h.fetch(:no_color, false)
      }
    end

    def render_tree(relation, sql)
      plan_data = run_plan(relation, format: "JSON")
      tree = Benedictus::Plan::Parser.parse(plan_data)
      Benedictus::Heuristics::Registry.annotate(tree)

      Benedictus::Renderers::TreeRenderer.new(
        tree,
        expression: @expression,
        color: color_choice,
        sql: sql_to_show(sql),
        footer: footer,
        output: @output
      ).render
    end

    def render_json(relation)
      plan_data = run_plan(relation, format: "JSON")
      Benedictus::Renderers::JsonRenderer.new(plan_data).render
    end

    def render_raw(relation)
      result = run_plan(relation, format: "TEXT")
      Benedictus::Renderers::RawRenderer.new(result).render
    end

    def run_plan(relation, format:)
      Benedictus::PlanRunner.call(
        relation: relation,
        analyze:  @options[:analyze],
        buffers:  @options[:buffers],
        verbose:  @options[:verbose],
        format:   format
      )
    end

    def color_choice
      return false if @options[:no_color]

      nil
    end

    def sql_to_show(sql)
      return nil unless @options[:sql]

      formatted_sql(sql)
    end

    def formatted_sql(sql)
      require "anbt-sql-formatter/formatter"
      rule = AnbtSql::Rule.new
      rule.keyword = AnbtSql::Rule::KEYWORD_UPPER_CASE
      AnbtSql::Formatter.new(rule).format(sql)
    rescue StandardError
      sql
    end

    def footer
      return ANALYZE_FOOTER if @options[:analyze]

      nil
    end

    def warn_unused_buffers
      return unless @options[:buffers] && !@options[:analyze]

      @error.puts("benedictus: --buffers is ignored without --analyze")
    end
  end
end

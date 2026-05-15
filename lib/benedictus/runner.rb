# frozen_string_literal: true

module Benedictus
  class Runner
    POSTGRESQL_ANALYZE_FOOTER = "Executed inside rolled-back transaction. " \
                                "Note: side effects of volatile Postgres functions " \
                                "(setval, pg_advisory_lock, pg_notify, dblink, …) are NOT reverted by ROLLBACK."

    MYSQL_ANALYZE_FOOTER = "WARNING: MySQL ANALYZE actually executes the query and cannot be rolled back! " \
                           "Side effects (database writes, emails, etc.) WILL occur."

    SQLITE_ANALYZE_FOOTER = nil # SQLite doesn't support ANALYZE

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

      check_mysql_analyze_safety(relation) if @options[:analyze]

      sql = relation.to_sql

      output_string =
        case @options[:format]
        when "tree" then render_tree(relation, sql)
        when "json" then render_json(relation)
        when "raw"  then render_raw(relation)
        else raise ArgumentError, "unknown format: #{@options[:format]}"
        end

      @output.puts(output_string)
    end

    HEURISTIC_OPTION_KEYS = %i[seq_scan_threshold drift_factor nested_loop_threshold per_row_cost_threshold].freeze

    private

    def normalize_options(options)
      h = options.to_h.transform_keys { |k| k.to_s.tr("-", "_").to_sym }
      {
        analyze: h.fetch(:analyze, false),
        force_analyze: h.fetch(:force_analyze, false),
        buffers: h.fetch(:buffers,  false),
        verbose: h.fetch(:verbose,  false),
        sql: h.fetch(:sql, false),
        format: h.fetch(:format, "tree"),
        no_color: h.fetch(:no_color, false)
      }.merge(HEURISTIC_OPTION_KEYS.each_with_object({}) { |k, acc| acc[k] = h[k] if h.key?(k) })
    end

    def heuristics_config
      HEURISTIC_OPTION_KEYS.each_with_object({}) do |key, acc|
        acc[key] = @options[key] unless @options[key].nil?
      end
    end

    def render_tree(relation, sql)
      adapter = Benedictus::Adapters::Factory.create(relation)
      plan_data = run_plan(relation, format: "JSON")
      tree = Benedictus::Plan::Parser.parse(plan_data, adapter: adapter)
      Benedictus::Heuristics::Registry.annotate(tree, config: heuristics_config, adapter: adapter)

      Benedictus::Renderers::TreeRenderer.new(
        tree,
        expression: @expression,
        color: color_choice,
        sql: sql_to_show(sql),
        footer: footer(adapter),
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
        analyze: @options[:analyze],
        buffers: @options[:buffers],
        verbose: @options[:verbose],
        format: format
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
      Benedictus::SqlFormatter.format(sql)
    end

    def footer(adapter = nil)
      return nil unless @options[:analyze]
      return POSTGRESQL_ANALYZE_FOOTER unless adapter

      case adapter.database_name.downcase
      when "mysql"
        MYSQL_ANALYZE_FOOTER
      when "sqlite"
        SQLITE_ANALYZE_FOOTER
      else # postgresql, postgis, or unknown
        POSTGRESQL_ANALYZE_FOOTER
      end
    end

    def warn_unused_buffers
      return unless @options[:buffers] && !@options[:analyze]

      @error.puts("benedictus: --buffers is ignored without --analyze")
    end

    def check_mysql_analyze_safety(relation)
      adapter = Benedictus::Adapters::Factory.create(relation)
      return unless adapter.database_name.downcase == "mysql"

      unless @options[:force_analyze]
        raise Benedictus::UnsafeQueryError,
              "MySQL ANALYZE executes queries and cannot be rolled back. " \
              "Use --force-analyze if you understand the risks."
      end

      # Warn user about the dangers
      warn_mysql_analyze
    end

    def warn_mysql_analyze
      color = Benedictus::Color.new(enabled: @error.tty? && !ENV["NO_COLOR"])
      warning = <<~WARN

        #{color.red("⚠️  WARNING: MySQL ANALYZE will execute this query for real!")}

        Unlike PostgreSQL, MySQL cannot rollback ANALYZE execution.
        ALL side effects WILL occur:
        - Database writes (INSERT, UPDATE, DELETE in triggers/stored procedures)
        - External API calls
        - Email sends
        - File system operations

        Press Ctrl+C now to cancel, or wait 3 seconds to continue...

      WARN

      @error.puts(warning)
      sleep 3
    end
  end
end

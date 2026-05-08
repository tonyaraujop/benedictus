# frozen_string_literal: true

module Benedictus
  class PlanRunner
    def self.call(**kwargs)
      new(**kwargs).call
    end

    def initialize(relation:, analyze: false, buffers: false, verbose: false, format: "JSON")
      @relation = relation
      @analyze  = analyze
      @buffers  = buffers
      @verbose  = verbose
      @format   = format
    end

    def call
      reject_raw_sql_adapter_under_analyze!

      sql = @relation.to_sql
      Benedictus::SafetyGuard.assert_select!(sql) if @analyze

      explain_sql = "EXPLAIN (#{options_string}) #{sql}"

      if @analyze
        Benedictus::SafetyGuard.with_rollback(@relation.klass) { execute(explain_sql) }
      else
        execute(explain_sql)
      end
    rescue StandardError => e
      raise if e.is_a?(Benedictus::Error)

      raise Benedictus::DatabaseError, "EXPLAIN failed: #{e.class}: #{e.message}"
    end

    private

    def reject_raw_sql_adapter_under_analyze!
      return unless @analyze
      return unless defined?(Benedictus::RelationResolver::RawSqlAdapter)
      return unless @relation.is_a?(Benedictus::RelationResolver::RawSqlAdapter)

      raise Benedictus::UnsafeQueryError,
            "--analyze cannot be used with raw SQL strings; pass an ActiveRecord::Relation."
    end

    def options_string
      opts = []
      opts << "ANALYZE" if @analyze
      opts << "BUFFERS" if @buffers && @analyze
      opts << "VERBOSE" if @verbose
      opts << "FORMAT #{@format}"
      opts.join(", ")
    end

    def execute(sql)
      result = @relation.klass.connection.exec_query(sql)
      return result if @format != "JSON"

      payload = extract_json_payload(result)
      JSON.parse(payload)
    end

    def extract_json_payload(result)
      rows = result.respond_to?(:rows) ? result.rows : result
      first = Array(rows).first
      first = first.first if first.is_a?(Array)
      first
    end
  end
end

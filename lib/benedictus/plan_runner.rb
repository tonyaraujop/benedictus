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

      adapter = Benedictus::Adapters::Factory.create(@relation)

      options = {
        analyze: @analyze,
        buffers: @buffers,
        verbose: @verbose,
        format: @format
      }

      if @analyze
        Benedictus::SafetyGuard.with_rollback(@relation.klass) { adapter.execute_explain(options) }
      else
        adapter.execute_explain(options)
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
  end
end

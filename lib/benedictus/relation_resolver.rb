# frozen_string_literal: true

module Benedictus
  class RelationResolver
    MAX_DEPTH = 5

    class RawSqlAdapter
      attr_reader :sql

      def initialize(sql)
        @sql = sql
      end

      def to_sql
        @sql
      end

      def klass
        defined?(ActiveRecord::Base) ? ActiveRecord::Base : nil
      end
    end

    def self.call(value)
      new.call(value)
    end

    def call(value, depth: 0)
      raise UnresolvableExpression, "exceeded resolution depth (#{MAX_DEPTH})" if depth > MAX_DEPTH

      return value if active_record_relation?(value)
      return call(value.call, depth: depth + 1) if value.respond_to?(:call)
      return call(value.to_relation, depth: depth + 1) if value.respond_to?(:to_relation)
      return RawSqlAdapter.new(value.to_sql) if value.respond_to?(:to_sql)

      raise UnresolvableExpression,
            "Expression returned a #{value.class}; expected an ActiveRecord::Relation " \
            "or something responding to .to_sql."
    end

    private

    def active_record_relation?(value)
      defined?(ActiveRecord::Relation) && value.is_a?(ActiveRecord::Relation)
    end
  end
end

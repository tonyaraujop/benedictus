# frozen_string_literal: true

module Benedictus
  class SafetyGuard
    BLOCK_COMMENT  = %r{\A/\*.*?\*/}m
    LINE_COMMENT   = /\A--[^\n]*(\n|\z)/
    LEADING_WS     = /\A\s+/

    def self.assert_select!(sql)
      keyword = first_keyword(sql)

      return if keyword.casecmp("SELECT").zero?
      return if keyword.casecmp("WITH").zero? && contains_no_data_modifying_cte?(sql)

      raise Benedictus::UnsafeQueryError,
            "--analyze can only be used with SELECT queries (got: #{keyword || '?'}...)"
    end

    def self.with_rollback(klass)
      raise ArgumentError, "klass must be an ActiveRecord model" unless klass.respond_to?(:transaction)

      result = nil
      klass.transaction(requires_new: true) do
        result = yield
        raise ActiveRecord::Rollback
      end
      result
    end

    def self.first_keyword(sql)
      stripped = strip_leading_noise(sql.to_s.dup)
      stripped[/\A[A-Za-z_]+/].to_s
    end

    def self.strip_leading_noise(sql)
      loop do
        before = sql.length
        sql.sub!(LEADING_WS, "")
        sql.sub!(LINE_COMMENT, "")
        sql.sub!(BLOCK_COMMENT, "")
        break if sql.length == before
      end
      sql
    end

    DATA_MODIFYING_CTE = /\b(insert|update|delete|merge|truncate)\b/i

    def self.contains_no_data_modifying_cte?(sql)
      !DATA_MODIFYING_CTE.match?(sql)
    end
  end
end

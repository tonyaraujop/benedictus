# frozen_string_literal: true

module Benedictus
  class Error < StandardError
    EXIT_CODE = 1

    def exit_code
      self.class::EXIT_CODE
    end
  end

  class RailsNotFoundError < Error
    EXIT_CODE = 2
  end

  class EvaluationError < Error
    EXIT_CODE = 3
  end

  class UnresolvableExpression < Error
    EXIT_CODE = 3
  end

  class UnsafeQueryError < Error
    EXIT_CODE = 4
  end

  class DatabaseError < Error
    EXIT_CODE = 5
  end

  class UnsupportedDatabaseError < DatabaseError
  end
end

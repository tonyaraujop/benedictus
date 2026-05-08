# frozen_string_literal: true

module Benedictus
  module Heuristics
    class Base
      def self.apply(node)
        new.apply(node)
      end

      def apply(_node)
        raise NotImplementedError, "#{self.class}#apply must return an Array<Warning>"
      end

      protected

      def warning(severity:, code:, message:, suggestion: nil)
        Warning.new(severity: severity, code: code, message: message, suggestion: suggestion)
      end
    end
  end
end

# frozen_string_literal: true

module Benedictus
  module Renderers
    class RawRenderer
      def initialize(result)
        @result = result
      end

      def render
        rows = @result.respond_to?(:rows) ? @result.rows : @result
        Array(rows).flatten.join("\n")
      end
    end
  end
end

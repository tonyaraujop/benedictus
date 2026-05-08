# frozen_string_literal: true

module Benedictus
  module Heuristics
    Warning = Struct.new(:severity, :code, :message, :suggestion, keyword_init: true) do
      SEVERITIES = %i[info warning critical].freeze

      def initialize(*)
        super
        raise ArgumentError, "severity must be one of #{SEVERITIES.inspect}" unless SEVERITIES.include?(severity)
      end
    end
  end
end

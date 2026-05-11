# frozen_string_literal: true

module Benedictus
  module Heuristics
    WARNING_SEVERITIES = %i[info warning critical].freeze

    Warning = Struct.new(:severity, :code, :message, :suggestion, keyword_init: true) do
      def initialize(*)
        super
        return if WARNING_SEVERITIES.include?(severity)

        raise ArgumentError, "severity must be one of #{WARNING_SEVERITIES.inspect}"
      end
    end
  end
end

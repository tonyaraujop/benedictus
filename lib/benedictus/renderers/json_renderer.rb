# frozen_string_literal: true

module Benedictus
  module Renderers
    class JsonRenderer
      def initialize(plan_data)
        @plan_data = plan_data
      end

      def render
        JSON.pretty_generate(@plan_data)
      end
    end
  end
end

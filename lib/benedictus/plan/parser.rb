# frozen_string_literal: true

module Benedictus
  module Plan
    class Parser
      class << self
        def parse(json)
          data = json.is_a?(String) ? JSON.parse(json) : json

          if data.is_a?(Array) && data.empty?
            raise Benedictus::DatabaseError, "EXPLAIN returned an empty result"
          end

          envelope = data.is_a?(Array) ? data.first : data

          unless envelope.is_a?(Hash) && envelope["Plan"].is_a?(Hash)
            raise Benedictus::DatabaseError,
                  "EXPLAIN output did not contain a top-level 'Plan' object"
          end

          root = build_node(envelope["Plan"])

          Tree.new(
            root,
            planning_time: envelope["Planning Time"],
            execution_time: envelope["Execution Time"],
            triggers: envelope["Triggers"] || [],
            raw: data
          )
        end

        private

        def build_node(raw)
          plans = raw["Plans"]
          children = plans.is_a?(Array) ? plans.map { |child| build_node(child) } : []
          Node.new(raw, children: children)
        end
      end
    end
  end
end

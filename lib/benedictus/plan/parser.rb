# frozen_string_literal: true

module Benedictus
  module Plan
    class Parser
      class << self
        def parse(json, adapter: nil)
          data = json.is_a?(String) ? JSON.parse(json) : json

          raise Benedictus::DatabaseError, "EXPLAIN returned an empty result" if data.is_a?(Array) && data.empty?

          envelope = data.is_a?(Array) ? data.first : data

          unless envelope.is_a?(Hash) && envelope["Plan"].is_a?(Hash)
            raise Benedictus::DatabaseError,
                  "EXPLAIN output did not contain a top-level 'Plan' object"
          end

          root = build_node(envelope["Plan"], adapter: adapter)

          Tree.new(
            root,
            planning_time: envelope["Planning Time"],
            execution_time: envelope["Execution Time"],
            triggers: envelope["Triggers"] || [],
            raw: data
          )
        end

        private

        def build_node(raw, adapter: nil)
          plans = raw["Plans"]
          children = plans.is_a?(Array) ? plans.map { |child| build_node(child, adapter: adapter) } : []

          normalized_raw = adapter ? adapter.normalize_node(raw) : raw

          Node.new(normalized_raw, children: children)
        end
      end
    end
  end
end

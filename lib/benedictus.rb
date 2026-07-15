# frozen_string_literal: true

require "json"

require_relative "benedictus/version"
require_relative "benedictus/errors"
require_relative "benedictus/color"
require_relative "benedictus/sql_formatter"
require_relative "benedictus/plan/node"
require_relative "benedictus/plan/tree"
require_relative "benedictus/plan/parser"
require_relative "benedictus/heuristics/warning"
require_relative "benedictus/heuristics/base"
require_relative "benedictus/heuristics/seq_scan_on_large_table"
require_relative "benedictus/heuristics/row_estimate_drift"
require_relative "benedictus/heuristics/external_sort"
require_relative "benedictus/heuristics/nested_loop_blowup"
require_relative "benedictus/heuristics/expensive_per_row_scan"
require_relative "benedictus/heuristics/registry"
require_relative "benedictus/adapters/base"
require_relative "benedictus/adapters/factory"
require_relative "benedictus/renderers/tree_renderer"
require_relative "benedictus/renderers/json_renderer"
require_relative "benedictus/renderers/raw_renderer"
require_relative "benedictus/safety_guard"
require_relative "benedictus/plan_runner"
require_relative "benedictus/expression_evaluator"
require_relative "benedictus/relation_resolver"
require_relative "benedictus/rails_loader"
require_relative "benedictus/runner"
require_relative "benedictus/cli"

module Benedictus
end

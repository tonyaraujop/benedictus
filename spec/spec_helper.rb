# frozen_string_literal: true

ENV["NO_COLOR"] = "1"

$LOAD_PATH.unshift File.expand_path("../lib", __dir__)

require "benedictus"

FIXTURES_ROOT = File.expand_path("fixtures", __dir__)

RSpec.configure do |config|
  config.expect_with :rspec do |c|
    c.syntax = :expect
  end

  config.mock_with :rspec do |c|
    c.verify_partial_doubles = true
  end

  config.disable_monkey_patching!
  config.order = :random
  Kernel.srand config.seed
end

def fixture_plan(name)
  path = File.join(FIXTURES_ROOT, "plans", "#{name}.json")
  JSON.parse(File.read(path))
end

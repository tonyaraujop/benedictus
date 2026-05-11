# frozen_string_literal: true

require "rspec/core/rake_task"
require "rubocop/rake_task"

RSpec::Core::RakeTask.new(:spec) do |t|
  t.pattern = "spec/benedictus/**/*_spec.rb"
end

RSpec::Core::RakeTask.new(:integration) do |t|
  t.pattern = "spec/integration/**/*_spec.rb"
end

RuboCop::RakeTask.new

task default: %i[spec rubocop]

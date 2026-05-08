# frozen_string_literal: true

require_relative "lib/benedictus/version"

Gem::Specification.new do |spec|
  spec.name        = "benedictus"
  spec.version     = Benedictus::VERSION
  spec.authors     = ["Antonio Paulino"]
  spec.email       = ["tonnyarauujo@gmail.com"]

  spec.summary     = "A query bem-dita — render PostgreSQL EXPLAIN as a colored tree from any Ruby/Rails expression."
  spec.description = <<~DESC
    Benedictus is a Rails developer's CLI for inspecting the execution plan
    of any ActiveRecord relation, scope, or query object. It boots the host
    Rails app, evaluates the expression you pass in, runs EXPLAIN (or EXPLAIN
    ANALYZE inside a rolled-back transaction), parses the JSON plan, and
    renders it as a colored, annotated tree with inline performance warnings.
  DESC
  spec.homepage    = "https://github.com/tonnyaraujo/benedictus"
  spec.license     = "MIT"

  spec.required_ruby_version = ">= 3.1"

  spec.metadata["homepage_uri"]      = spec.homepage
  spec.metadata["source_code_uri"]   = spec.homepage
  spec.metadata["changelog_uri"]     = "#{spec.homepage}/blob/main/CHANGELOG.md"
  spec.metadata["rubygems_mfa_required"] = "true"

  spec.files = Dir.chdir(__dir__) do
    Dir["lib/**/*.rb", "exe/*", "README.md", "LICENSE", "CHANGELOG.md"]
  end

  spec.bindir      = "exe"
  spec.executables = %w[benedictus bnd bemdito]
  spec.require_paths = ["lib"]

  spec.add_dependency "anbt-sql-formatter", "~> 0.1"
  spec.add_dependency "pastel", "~> 0.8"
  spec.add_dependency "thor", "~> 1.0"
end

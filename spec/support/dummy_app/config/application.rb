# frozen_string_literal: true

require_relative "boot"

require "active_record/railtie"

module Dummy
  class Application < Rails::Application
    config.root = File.expand_path("..", __dir__)
    config.api_only = true
    config.eager_load = false
    config.logger = Logger.new(IO::NULL)
  end
end

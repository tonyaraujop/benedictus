# frozen_string_literal: true

module Benedictus
  class RailsLoader
    ENV_VAR = "BENEDICTUS_RAILS_ENV"

    def self.load!(start_dir: Dir.pwd)
      new(start_dir: start_dir).load!
    end

    def initialize(start_dir: Dir.pwd)
      @start_dir = File.expand_path(start_dir)
    end

    def load!
      ENV["RAILS_ENV"] ||= ENV[ENV_VAR] || "development"

      env_path = locate_environment_rb
      require env_path
      env_path
    end

    private

    def locate_environment_rb
      dir = @start_dir
      loop do
        candidate = File.join(dir, "config", "environment.rb")
        return candidate if File.file?(candidate)

        parent = File.dirname(dir)
        break if parent == dir

        dir = parent
      end

      raise Benedictus::RailsNotFoundError,
            "Could not find config/environment.rb above #{@start_dir}. Run benedictus from inside a Rails application."
    end
  end
end

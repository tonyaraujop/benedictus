# frozen_string_literal: true

require "thor"

module Benedictus
  class CLI < Thor
    map %w[--version -v] => :version

    desc "version", "Print the Benedictus version"
    def version
      puts Benedictus::VERSION
    end

    def self.exit_on_failure?
      true
    end
  end
end

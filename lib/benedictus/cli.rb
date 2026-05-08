# frozen_string_literal: true

require "thor"

module Benedictus
  class CLI < Thor
    default_task :explain
    map %w[--version -v] => :version

    class << self
      def exit_on_failure?
        true
      end

      def start(given_args = ARGV, config = {})
        args = Array(given_args)
        if args.any? && !args.first.start_with?("-") && !command_name?(args.first)
          args = ["explain", *args]
        end
        super(args, config)
      end

      def command_name?(name)
        all_tasks.key?(name.to_s) || name == "help"
      end
    end

    desc "explain EXPRESSION", "Render an EXPLAIN tree for a Ruby/Rails expression"
    long_desc <<~DESC
      Evaluates EXPRESSION inside the host Rails app and renders the
      EXPLAIN plan of the resolved ActiveRecord::Relation as a colored,
      annotated tree. Pass --analyze to run EXPLAIN ANALYZE inside a
      rolled-back transaction (SELECT-only).
    DESC
    option :analyze,    type: :boolean, default: false, aliases: ["--analyse"],
                        desc: "Run EXPLAIN ANALYZE inside a rolled-back transaction"
    option :format,     type: :string,  default: "tree", enum: %w[tree json raw],
                        desc: "Output format"
    option :sql,        type: :boolean, default: false,
                        desc: "Print the SQL being analyzed"
    option :buffers,    type: :boolean, default: false,
                        desc: "Include buffer usage info (requires --analyze)"
    option :verbose,    type: :boolean, default: false,
                        desc: "Enable verbose plan output"
    option :"no-color", type: :boolean, default: false,
                        desc: "Disable colored output"
    def explain(expression)
      Benedictus::Runner.new(expression: expression, options: options).call
    rescue Benedictus::Error => e
      handle_error(e)
    end

    desc "version", "Print the Benedictus version"
    def version
      puts Benedictus::VERSION
    end

    private

    def handle_error(error)
      pastel = Pastel.new(enabled: $stderr.tty? && !ENV["NO_COLOR"])
      $stderr.puts(pastel.red("benedictus: #{error.message}"))
      exit error.exit_code
    end
  end
end

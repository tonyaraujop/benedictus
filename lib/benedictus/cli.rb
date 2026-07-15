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
        return super if args.empty?
        return super if dispatchable_directly?(args.first)

        super(["explain", *args], config)
      end

      def dispatchable_directly?(arg)
        return true if all_tasks.key?(arg.to_s)
        return true if arg == "help"

        # Match Thor-style flags: -x, --foo, --foo-bar.
        # Does NOT match expressions starting with `-`, e.g. `-1.times`, `-User.count`.
        arg.match?(/\A--?[a-zA-Z][\w-]*\z/)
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
    option :"force-analyze", type: :boolean, default: false,
                             desc: "Force ANALYZE on MySQL (executes query, cannot rollback)"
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
    option :"seq-scan-threshold",     type: :numeric, banner: "ROWS",
                                      desc: "Min plan_rows for a Seq Scan to be flagged (default: 10000)"
    option :"drift-factor",           type: :numeric, banner: "X",
                                      desc: "Min actual/plan ratio to flag row-estimate drift (default: 10)"
    option :"nested-loop-threshold",  type: :numeric, banner: "LOOPS",
                                      desc: "Min inner loops to flag a Nested Loop blowup (default: 10000)"
    option :"per-row-cost-threshold", type: :numeric, banner: "COST",
                                      desc: "Min per-row cost to flag an expensive scan (default: 1.0)"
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
      color = Benedictus::Color.new(enabled: $stderr.tty? && !ENV["NO_COLOR"])
      warn(color.red("benedictus: #{error.message}"))
      exit error.exit_code
    end
  end
end

# frozen_string_literal: true

require "stringio"

RSpec.describe Benedictus::Runner do
  let(:json_plan) { File.read(File.join(FIXTURES_ROOT, "plans", "hash_join.json")) }

  let(:fake_klass) do
    plan = json_plan
    klass = Class.new(ActiveRecord::Base) do
      conn = Class.new do
        define_method(:exec_query) do |_sql|
          Struct.new(:rows).new([[plan]])
        end

        define_method(:adapter_name) { "PostgreSQL" }
      end.new

      define_singleton_method(:connection) { conn }
      define_singleton_method(:transaction) do |**_, &blk|
        blk.call
      rescue ActiveRecord::Rollback
        nil
      end
    end
    klass
  end

  let(:fake_relation) do
    klass_for_relation = fake_klass
    Class.new do
      define_method(:to_sql) { "SELECT 1" }
      define_method(:klass)  { klass_for_relation }
    end.new
  end

  let(:expression) { "FakeExpression" }
  let(:output)     { StringIO.new }

  let(:error_io) { StringIO.new }

  before do
    stub_const("ActiveRecord::Base", Class.new)
    stub_const("ActiveRecord::Rollback", Class.new(StandardError))
    relation = fake_relation
    stub_const("ActiveRecord::Relation", relation.class)
    stub_const("FakeExpression", relation)
  end

  def runner(opts = {})
    described_class.new(
      expression: expression,
      options: opts,
      output: output,
      error: error_io,
      skip_rails_load: true
    )
  end

  describe "#call (tree format)" do
    it "renders an annotated colored tree to the output" do
      runner(format: "tree", "no-color": true).call
      out = output.string

      expect(out).to include("Query: FakeExpression")
      expect(out).to include("Hash Join")
      expect(out).to include("⚠")
      expect(out).to include("Seq Scan on a table")
    end

    it "appends the rolled-back footer with --analyze" do
      runner(format: "tree", analyze: true, "no-color": true).call

      expect(output.string).to include("Executed inside rolled-back transaction.")
    end

    it "shows formatted SQL when --sql is set" do
      runner(format: "tree", sql: true, "no-color": true).call

      expect(output.string).to include("SQL:")
      expect(output.string).to include("SELECT")
    end
  end

  describe "#call (json format)" do
    it "pretty-prints the raw JSON plan" do
      runner(format: "json").call

      parsed = JSON.parse(output.string)
      expect(parsed.first["Plan"]["Node Type"]).to eq("Hash Join")
    end
  end

  describe "#call (raw format)" do
    it "prints the raw EXPLAIN result" do
      runner(format: "raw").call

      expect(output.string).to include("Hash Join")
    end
  end

  describe "option normalization" do
    it "accepts string keys with dashes (Thor-style)" do
      runner({ "no-color" => true, "analyze" => false }).call

      expect(output.string).not_to match(/\e\[/)
    end
  end

  describe "--buffers without --analyze" do
    it "writes a warning to stderr (ERD §5.5)" do
      runner(format: "tree", "no-color": true, buffers: true, analyze: false).call

      expect(error_io.string).to include("--buffers is ignored without --analyze")
    end

    it "stays silent when --buffers is paired with --analyze" do
      runner(format: "tree", "no-color": true, buffers: true, analyze: true).call

      expect(error_io.string).to be_empty
    end
  end

  describe "analyze footer wording" do
    it "names the volatile-function caveat" do
      runner(format: "tree", analyze: true, "no-color": true).call

      expect(output.string).to include("Executed inside rolled-back transaction.")
      expect(output.string).to match(/volatile.*setval|pg_advisory_lock|pg_notify|dblink/)
    end
  end
end

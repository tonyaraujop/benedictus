# frozen_string_literal: true

require "stringio"
require "tmpdir"

RSpec.describe Benedictus::CLI do
  describe ".start" do
    it "prints the version with --version" do
      out = capture_stdout { described_class.start(["--version"]) }
      expect(out.strip).to eq(Benedictus::VERSION)
    end

    it "prints the version with -v" do
      out = capture_stdout { described_class.start(["-v"]) }
      expect(out.strip).to eq(Benedictus::VERSION)
    end

    it "prints the version with the version task" do
      out = capture_stdout { described_class.start(["version"]) }
      expect(out.strip).to eq(Benedictus::VERSION)
    end

    it "prints top-level help" do
      out = capture_stdout { described_class.start(["help"]) }
      expect(out).to include("explain EXPRESSION")
    end

    it "prints per-task help with all options" do
      out = capture_stdout { described_class.start(["help", "explain"]) }
      expect(out).to include("--analyze")
      expect(out).to include("--format")
      expect(out).to include("--sql")
      expect(out).to include("--no-color")
    end
  end

  describe ".dispatchable_directly?" do
    it "treats registered tasks as direct dispatch" do
      expect(described_class.dispatchable_directly?("explain")).to be(true)
      expect(described_class.dispatchable_directly?("version")).to be(true)
      expect(described_class.dispatchable_directly?("help")).to be(true)
    end

    it "treats Thor-style flags as direct dispatch" do
      expect(described_class.dispatchable_directly?("--version")).to be(true)
      expect(described_class.dispatchable_directly?("-v")).to be(true)
      expect(described_class.dispatchable_directly?("--no-color")).to be(true)
      expect(described_class.dispatchable_directly?("--analyze")).to be(true)
    end

    it "wraps Ruby expressions starting with a minus (review fix)" do
      expect(described_class.dispatchable_directly?("-1.times")).to be(false)
      expect(described_class.dispatchable_directly?("-User.count")).to be(false)
      expect(described_class.dispatchable_directly?("-(User.where).count")).to be(false)
    end

    it "wraps regular expressions" do
      expect(described_class.dispatchable_directly?("User.active")).to be(false)
      expect(described_class.dispatchable_directly?("User.where(active: true)")).to be(false)
    end
  end

  describe "error mapping" do
    it "exits 2 when no Rails app is found" do
      Dir.chdir(Dir.tmpdir) do
        captured = capture_stderr do
          expect { described_class.start(["explain", "User.all"]) }
            .to raise_error(SystemExit) { |e| expect(e.status).to eq(2) }
        end
        expect(captured).to include("benedictus:")
      end
    end
  end

  def capture_stdout
    original = $stdout
    $stdout = StringIO.new
    yield
    $stdout.string
  ensure
    $stdout = original
  end

  def capture_stderr
    original = $stderr
    $stderr = StringIO.new
    yield
    $stderr.string
  ensure
    $stderr = original
  end
end

# frozen_string_literal: true

require "fileutils"
require "tmpdir"

RSpec.describe Benedictus::RailsLoader do
  describe "#load!" do
    it "raises RailsNotFoundError when no config/environment.rb is found" do
      Dir.mktmpdir do |dir|
        expect { described_class.new(start_dir: dir).load! }
          .to raise_error(Benedictus::RailsNotFoundError, %r{config/environment\.rb})
      end
    end

    it "finds environment.rb in the start dir" do
      Dir.mktmpdir do |dir|
        FileUtils.mkdir_p(File.join(dir, "config"))
        marker_path = File.join(dir, "config", "environment.rb")
        File.write(marker_path, "# loaded marker")
        loaded = described_class.new(start_dir: dir).load!

        expect(loaded).to eq(marker_path)
      end
    end

    it "walks up to find environment.rb in a parent directory" do
      Dir.mktmpdir do |root|
        nested = File.join(root, "a", "b", "c")
        FileUtils.mkdir_p(nested)
        FileUtils.mkdir_p(File.join(root, "config"))
        path = File.join(root, "config", "environment.rb")
        File.write(path, "# loaded marker")

        loaded = described_class.new(start_dir: nested).load!

        expect(loaded).to eq(path)
      end
    end

    it "honors BENEDICTUS_RAILS_ENV when RAILS_ENV is unset" do
      Dir.mktmpdir do |dir|
        FileUtils.mkdir_p(File.join(dir, "config"))
        File.write(File.join(dir, "config", "environment.rb"), "# noop")

        original_env = ENV.fetch("RAILS_ENV", nil)
        original_ben = ENV.fetch("BENEDICTUS_RAILS_ENV", nil)
        ENV["RAILS_ENV"] = nil
        ENV["BENEDICTUS_RAILS_ENV"] = "test"

        described_class.new(start_dir: dir).load!

        expect(ENV.fetch("RAILS_ENV", nil)).to eq("test")
      ensure
        ENV["RAILS_ENV"] = original_env
        ENV["BENEDICTUS_RAILS_ENV"] = original_ben
      end
    end
  end
end

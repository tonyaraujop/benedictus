# frozen_string_literal: true

RSpec.describe Benedictus::Adapters::Factory do
  describe ".create" do
    let(:relation) { double("relation") }
    let(:klass) { double("klass") }
    let(:connection) { double("connection") }

    before do
      allow(relation).to receive(:klass).and_return(klass)
      allow(klass).to receive(:connection).and_return(connection)
    end

    context "with PostgreSQL adapter" do
      before do
        allow(connection).to receive(:adapter_name).and_return("PostgreSQL")
      end

      it "returns PostgresqlAdapter instance" do
        adapter = described_class.create(relation)
        expect(adapter).to be_a(Benedictus::Adapters::PostgresqlAdapter)
      end
    end

    context "with PostGIS adapter" do
      before do
        allow(connection).to receive(:adapter_name).and_return("PostGIS")
      end

      it "returns PostgresqlAdapter instance" do
        adapter = described_class.create(relation)
        expect(adapter).to be_a(Benedictus::Adapters::PostgresqlAdapter)
      end
    end

    context "with MySQL2 adapter" do
      before do
        allow(connection).to receive(:adapter_name).and_return("Mysql2")
      end

      it "returns MysqlAdapter instance" do
        adapter = described_class.create(relation)
        expect(adapter).to be_a(Benedictus::Adapters::MysqlAdapter)
      end
    end

    context "with Trilogy adapter" do
      before do
        allow(connection).to receive(:adapter_name).and_return("Trilogy")
      end

      it "returns MysqlAdapter instance" do
        adapter = described_class.create(relation)
        expect(adapter).to be_a(Benedictus::Adapters::MysqlAdapter)
      end
    end

    context "with SQLite3 adapter" do
      before do
        allow(connection).to receive(:adapter_name).and_return("SQLite")
      end

      it "returns SqliteAdapter instance" do
        adapter = described_class.create(relation)
        expect(adapter).to be_a(Benedictus::Adapters::SqliteAdapter)
      end
    end

    context "with unsupported adapter" do
      before do
        allow(connection).to receive(:adapter_name).and_return("Oracle")
      end

      it "raises UnsupportedDatabaseError" do
        expect { described_class.create(relation) }
          .to raise_error(Benedictus::UnsupportedDatabaseError, /oracle.*not supported/i)
      end
    end

    context "when adapter detection fails" do
      before do
        allow(klass).to receive(:connection).and_raise(StandardError, "connection failed")
      end

      it "raises DatabaseError" do
        expect { described_class.create(relation) }
          .to raise_error(Benedictus::DatabaseError, /could not detect database adapter/i)
      end
    end
  end

  describe ".normalize_adapter_name" do
    it "normalizes postgresql" do
      expect(described_class.normalize_adapter_name("postgresql")).to eq("postgresql")
    end

    it "normalizes postgis to postgresql" do
      expect(described_class.normalize_adapter_name("postgis")).to eq("postgresql")
    end

    it "normalizes mysql2 to mysql" do
      expect(described_class.normalize_adapter_name("mysql2")).to eq("mysql")
    end

    it "normalizes trilogy to mysql" do
      expect(described_class.normalize_adapter_name("trilogy")).to eq("mysql")
    end

    it "normalizes sqlite3 to sqlite" do
      expect(described_class.normalize_adapter_name("sqlite3")).to eq("sqlite")
    end

    it "returns unknown adapter names as-is" do
      expect(described_class.normalize_adapter_name("oracle")).to eq("oracle")
    end
  end
end

# frozen_string_literal: true

RSpec.describe Benedictus::SafetyGuard do
  describe ".assert_select!" do
    it "accepts a plain SELECT" do
      expect { described_class.assert_select!("SELECT * FROM users") }.not_to raise_error
    end

    it "accepts a SELECT with leading whitespace" do
      expect { described_class.assert_select!("    SELECT 1") }.not_to raise_error
      expect { described_class.assert_select!("\n\n  SELECT 1") }.not_to raise_error
    end

    it "accepts SELECT after a line comment" do
      expect { described_class.assert_select!("-- some note\nSELECT 1") }.not_to raise_error
    end

    it "accepts SELECT after a block comment" do
      expect { described_class.assert_select!("/* note */ SELECT 1") }.not_to raise_error
    end

    it "accepts SELECT after a mix of comments and whitespace" do
      sql = "  -- header\n   /* prelude */\n\nSELECT 1"
      expect { described_class.assert_select!(sql) }.not_to raise_error
    end

    it "accepts a read-only WITH (CTE) chain that ends in SELECT" do
      sql = "WITH recent_users AS (SELECT * FROM users) SELECT * FROM recent_users"
      expect { described_class.assert_select!(sql) }.not_to raise_error
    end

    it "rejects UPDATE" do
      expect { described_class.assert_select!("UPDATE users SET name='x'") }
        .to raise_error(Benedictus::UnsafeQueryError, /UPDATE/)
    end

    it "rejects DELETE" do
      expect { described_class.assert_select!("DELETE FROM users") }
        .to raise_error(Benedictus::UnsafeQueryError, /DELETE/)
    end

    it "rejects INSERT" do
      expect { described_class.assert_select!("INSERT INTO users (a) VALUES (1)") }
        .to raise_error(Benedictus::UnsafeQueryError)
    end

    it "rejects TRUNCATE / ALTER / DROP / GRANT" do
      %w[TRUNCATE ALTER DROP GRANT REVOKE CREATE].each do |kw|
        expect { described_class.assert_select!("#{kw} users") }
          .to raise_error(Benedictus::UnsafeQueryError, /#{kw}/)
      end
    end

    it "rejects mutating queries hidden behind comments" do
      expect { described_class.assert_select!("-- pretend SELECT\nDELETE FROM users") }
        .to raise_error(Benedictus::UnsafeQueryError, /DELETE/)
    end

    it "rejects WITH ... DELETE (data-modifying CTE)" do
      sql = "WITH d AS (DELETE FROM users RETURNING *) SELECT * FROM d"
      expect { described_class.assert_select!(sql) }
        .to raise_error(Benedictus::UnsafeQueryError)
    end
  end

  describe ".with_rollback" do
    before do
      stub_const("ActiveRecord::Rollback", Class.new(StandardError))
    end

    it "yields inside a rolled-back transaction and returns the block result" do
      klass = Class.new do
        def self.transaction(**)
          yield
        rescue ActiveRecord::Rollback
          # swallow as AR does
        end
      end

      result = described_class.with_rollback(klass) { 42 }

      expect(result).to eq(42)
    end

    it "raises ArgumentError for non-AR klasses" do
      expect { described_class.with_rollback(Object.new) { 1 } }
        .to raise_error(ArgumentError, /ActiveRecord/)
    end
  end
end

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

    it "accepts a SELECT with a single trailing semicolon" do
      expect { described_class.assert_select!("SELECT 1;") }.not_to raise_error
      expect { described_class.assert_select!("SELECT 1;\n") }.not_to raise_error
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

    it "rejects TRUNCATE / ALTER / DROP / GRANT / CREATE / REVOKE" do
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

    describe "multi-statement defense (H-1)" do
      it "rejects two SELECTs separated by a semicolon" do
        expect { described_class.assert_select!("SELECT 1; SELECT 2") }
          .to raise_error(Benedictus::UnsafeQueryError, /multi-statement/)
      end

      it "rejects SELECT followed by DELETE" do
        expect { described_class.assert_select!("SELECT 1; DELETE FROM users") }
          .to raise_error(Benedictus::UnsafeQueryError, /multi-statement/)
      end

      it "ignores semicolons inside string literals" do
        expect { described_class.assert_select!("SELECT * FROM users WHERE bio = 'a; b'") }
          .not_to raise_error
      end

      it "ignores semicolons inside dollar-quoted strings" do
        expect { described_class.assert_select!("SELECT $$a; b$$") }.not_to raise_error
      end

      it "ignores semicolons inside line comments" do
        expect { described_class.assert_select!("SELECT 1 -- a;b") }.not_to raise_error
      end
    end

    describe "string-literal awareness for DML scan (H-2)" do
      it "accepts WITH ... SELECT with a DML keyword inside a string literal" do
        sql = "WITH x AS (SELECT * FROM users WHERE bio = 'I will DELETE you') SELECT * FROM x"
        expect { described_class.assert_select!(sql) }.not_to raise_error
      end

      it "accepts WITH ... SELECT with a DML keyword inside a dollar-quoted string" do
        sql = "WITH x AS (SELECT $$ can I UPDATE you $$) SELECT 1"
        expect { described_class.assert_select!(sql) }.not_to raise_error
      end

      it "accepts WITH ... SELECT with a DML keyword inside a block comment" do
        sql = "WITH x AS (SELECT 1 /* will not delete */) SELECT 1"
        expect { described_class.assert_select!(sql) }.not_to raise_error
      end
    end

    describe "nested block comments (M-1)" do
      it "handles Postgres-style nested block comments around a SELECT" do
        sql = "/* outer /* inner */ still inside */ SELECT 1"
        expect { described_class.assert_select!(sql) }.not_to raise_error
      end

      it "rejects mutation hidden in non-nested-comment trailing content" do
        sql = "/* outer */ DELETE FROM users"
        expect { described_class.assert_select!(sql) }
          .to raise_error(Benedictus::UnsafeQueryError, /DELETE/)
      end
    end
  end

  describe ".with_rollback" do
    before do
      stub_const("ActiveRecord::Rollback", Class.new(StandardError))
      stub_const("ActiveRecord::Base", Class.new)
    end

    it "yields inside a rolled-back transaction and returns the block result" do
      klass = Class.new(ActiveRecord::Base) do
        def self.transaction(**)
          yield
        rescue ActiveRecord::Rollback
          nil
        end
      end

      result = described_class.with_rollback(klass) { 42 }

      expect(result).to eq(42)
    end

    it "raises ArgumentError for a class that responds to :transaction but is not <= ActiveRecord::Base" do
      fake = Class.new do
        def self.transaction(**)
          yield
        end
      end

      expect { described_class.with_rollback(fake) { 1 } }
        .to raise_error(ArgumentError, /ActiveRecord::Base/)
    end

    it "raises ArgumentError for a non-class value" do
      expect { described_class.with_rollback(Object.new) { 1 } }
        .to raise_error(ArgumentError, /ActiveRecord::Base/)
    end
  end
end

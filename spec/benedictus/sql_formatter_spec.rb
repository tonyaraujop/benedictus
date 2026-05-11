# frozen_string_literal: true

RSpec.describe Benedictus::SqlFormatter do
  describe ".format" do
    it "returns empty string for nil / empty input" do
      expect(described_class.format(nil)).to eq("")
      expect(described_class.format("")).to  eq("")
    end

    it "breaks a simple SELECT into clause-per-line form" do
      out = described_class.format(
        %(SELECT "users".* FROM "users" WHERE "users"."active" = TRUE ORDER BY "users"."created_at" DESC)
      )

      expect(out).to eq(<<~SQL.chomp)
        SELECT
          "users".*
        FROM
          "users"
        WHERE
          "users"."active" = TRUE
        ORDER BY
          "users"."created_at" DESC
      SQL
    end

    it "uppercases lowercase keywords" do
      out = described_class.format(%(select 1 from t where x = 2 order by y))
      expect(out).to include("SELECT", "FROM", "WHERE", "ORDER BY")
      expect(out).not_to include("select", "where")
    end

    it "ignores keywords inside single-quoted string literals" do
      out = described_class.format(%(SELECT * FROM t WHERE bio = 'I will DELETE you and SELECT my future'))
      # The DELETE and embedded SELECT must NOT cause clause breaks.
      expect(out.scan(/^SELECT$/).count).to eq(1)
      expect(out).to include("'I will DELETE you and SELECT my future'")
    end

    it "ignores keywords inside double-quoted identifiers" do
      out = described_class.format(%(SELECT "from_date" FROM "select_log"))
      expect(out).to include(%("from_date"))
      expect(out).to include(%("select_log"))
      # The identifier "select_log" should not introduce a second SELECT line.
      expect(out.scan(/^SELECT$/).count).to eq(1)
    end

    it "ignores keywords inside line comments and block comments" do
      sql = "SELECT 1 -- WHERE never\nFROM t /* and ORDER BY ignored */ WHERE x = 1"
      out = described_class.format(sql)
      expect(out.scan(/^WHERE$/).count).to eq(1)
      expect(out).to include("-- WHERE never")
      expect(out).to include("/* and ORDER BY ignored */")
    end

    it "handles multi-word keywords (INNER JOIN, LEFT OUTER JOIN, GROUP BY)" do
      sql = "SELECT * FROM a INNER JOIN b ON a.id = b.aid LEFT OUTER JOIN c ON c.id = b.cid GROUP BY a.id"
      out = described_class.format(sql)
      expect(out).to include("\nINNER JOIN\n")
      expect(out).to include("\nLEFT OUTER JOIN\n")
      expect(out).to include("\nGROUP BY\n")
      # The JOIN alone should not also break "INNER JOIN" or "LEFT OUTER JOIN".
      expect(out).not_to match(/^JOIN$/)
    end

    it "preserves numeric literals (placeholder collision regression)" do
      out = described_class.format(%(SELECT id FROM users WHERE id = 5 LIMIT 10))
      expect(out).to include("= 5")
      expect(out).to include("\nLIMIT\n  10")
    end

    it "handles dollar-quoted strings" do
      out = described_class.format(%(SELECT $$weird 'string' with FROM in it$$ FROM t))
      expect(out).to include("$$weird 'string' with FROM in it$$")
      expect(out.scan(/^FROM$/).count).to eq(1)
    end

    it "is idempotent for already-formatted SQL" do
      sql = "SELECT 1 FROM t"
      once  = described_class.format(sql)
      twice = described_class.format(once)
      expect(twice).to eq(once)
    end
  end
end

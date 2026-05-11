# frozen_string_literal: true

RSpec.describe Benedictus::RelationResolver do
  describe ".call" do
    it "returns ActiveRecord::Relation values as-is" do
      stub_const("ActiveRecord::Relation", Class.new)
      relation = ActiveRecord::Relation.new

      expect(described_class.call(relation)).to be(relation)
    end

    it "invokes :call on query objects and recurses on the result" do
      stub_const("ActiveRecord::Relation", Class.new)
      relation = ActiveRecord::Relation.new
      query_object = double("QueryObject", call: relation)

      expect(described_class.call(query_object)).to be(relation)
    end

    it "honors :to_relation when present" do
      stub_const("ActiveRecord::Relation", Class.new)
      relation = ActiveRecord::Relation.new
      thing_class = Class.new do
        define_method(:to_relation) { relation }
      end

      expect(described_class.call(thing_class.new)).to be(relation)
    end

    it "wraps a to_sql-only object in a RawSqlAdapter" do
      sql_class = Class.new do
        def to_sql = "SELECT 1"
      end

      result = described_class.call(sql_class.new)

      expect(result).to be_a(Benedictus::RelationResolver::RawSqlAdapter)
      expect(result.to_sql).to eq("SELECT 1")
    end

    it "raises UnresolvableExpression when nothing matches" do
      expect { described_class.call(42) }
        .to raise_error(Benedictus::UnresolvableExpression, /Integer/)
    end

    it "guards against deep recursion through :call" do
      infinite = Object.new
      def infinite.call
        self
      end

      def infinite.respond_to?(name, *)
        name == :call
      end

      expect { described_class.call(infinite) }
        .to raise_error(Benedictus::UnresolvableExpression, /depth/)
    end
  end
end

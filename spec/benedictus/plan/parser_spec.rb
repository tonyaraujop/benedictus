# frozen_string_literal: true

RSpec.describe Benedictus::Plan::Parser do
  describe ".parse" do
    it "parses a simple Seq Scan plan" do
      tree = described_class.parse(fixture_plan("seq_scan_simple"))

      expect(tree).to be_a(Benedictus::Plan::Tree)
      expect(tree.root.node_type).to eq("Seq Scan")
      expect(tree.root.relation_name).to eq("users")
      expect(tree.root.total_cost).to eq(155.00)
      expect(tree.root.plan_rows).to eq(1500)
      expect(tree.root.filter).to eq("(active = true)")
      expect(tree.root.children).to be_empty
      expect(tree.planning_time).to eq(0.123)
      expect(tree.execution_time).to be_nil
      expect(tree.analyzed?).to be(false)
    end

    it "marks the tree as analyzed when actual times are present" do
      tree = described_class.parse(fixture_plan("seq_scan_large_analyzed"))

      expect(tree.analyzed?).to be(true)
      expect(tree.root.actual_total_time).to eq(389.245)
      expect(tree.root.actual_rows).to eq(120_000)
      expect(tree.execution_time).to eq(410.512)
      expect(tree.total_time).to eq(410.512)
    end

    it "parses an Index Scan plan and exposes index_name + index_cond" do
      tree = described_class.parse(fixture_plan("index_scan"))

      expect(tree.root.node_type).to eq("Index Scan")
      expect(tree.root.index_name).to eq("index_users_on_active")
      expect(tree.root.index_cond).to eq("(active = true)")
    end

    it "parses a Hash Join with nested children" do
      tree = described_class.parse(fixture_plan("hash_join"))

      expect(tree.root.node_type).to eq("Hash Join")
      expect(tree.root.hash_cond).to eq("(orders.user_id = users.id)")
      expect(tree.root.children.length).to eq(2)

      outer, inner = tree.root.children
      expect(outer.node_type).to eq("Seq Scan")
      expect(outer.relation_name).to eq("orders")
      expect(inner.node_type).to eq("Hash")
      expect(inner.children.length).to eq(1)
      expect(inner.children.first.node_type).to eq("Index Scan")
      expect(inner.children.first.index_name).to eq("index_users_on_active")
    end

    it "parses Nested Loop with high actual_loops on inner side" do
      tree = described_class.parse(fixture_plan("nested_loop"))

      expect(tree.root.node_type).to eq("Nested Loop")
      inner = tree.root.children.find { |c| c.parent_relationship == "Inner" }
      expect(inner.actual_loops).to eq(50_000)
    end

    it "parses Sort with external merge metadata" do
      tree = described_class.parse(fixture_plan("sort_external"))

      expect(tree.root.node_type).to eq("Sort")
      expect(tree.root.sort_method).to eq("external merge")
      expect(tree.root.sort_space_type).to eq("Disk")
      expect(tree.root.sort_key).to eq(["created_at DESC"])
    end

    it "parses Aggregate plans" do
      tree = described_class.parse(fixture_plan("aggregate"))

      expect(tree.root.node_type).to eq("Aggregate")
      expect(tree.root.strategy).to eq("Plain")
      expect(tree.root.children.first.node_type).to eq("Seq Scan")
    end

    it "parses Bitmap Heap Scan with a Bitmap Index Scan child" do
      tree = described_class.parse(fixture_plan("bitmap_heap_scan"))

      expect(tree.root.node_type).to eq("Bitmap Heap Scan")
      expect(tree.root.recheck_cond).to include("foo@example.com")
      expect(tree.root.children.first.node_type).to eq("Bitmap Index Scan")
      expect(tree.root.children.first.index_name).to eq("index_users_on_email")
    end

    it "parses CTE Scan plans" do
      tree = described_class.parse(fixture_plan("cte"))

      expect(tree.root.node_type).to eq("CTE Scan")
      expect(tree.root.children.first.subplan_name).to eq("CTE recent_orders")
    end

    it "accepts a JSON string as well as a parsed hash/array" do
      raw = File.read(File.join(FIXTURES_ROOT, "plans", "seq_scan_simple.json"))
      tree = described_class.parse(raw)

      expect(tree.root.node_type).to eq("Seq Scan")
    end

    it "stores unrecognized keys under attrs" do
      tree = described_class.parse(fixture_plan("seq_scan_large_analyzed"))

      expect(tree.root.attrs).to include("Rows Removed by Filter" => 0)
      expect(tree.root.attrs).not_to have_key("Node Type")
      expect(tree.root.attrs).not_to have_key("Plans")
    end

    it "raises DatabaseError when the envelope has no Plan" do
      expect { described_class.parse([{ "Foo" => 1 }]) }
        .to raise_error(Benedictus::DatabaseError, /did not contain.*Plan/)
    end

    it "raises DatabaseError on an empty array envelope (review fix)" do
      expect { described_class.parse([]) }
        .to raise_error(Benedictus::DatabaseError, /empty/)
    end

    it "treats an unexpected non-array Plans value as no children (R2 defensiveness)" do
      raw = fixture_plan("seq_scan_simple")
      raw.first["Plan"]["Plans"] = "oops not an array"
      expect { described_class.parse(raw) }.not_to raise_error
      expect(described_class.parse(raw).root.children).to eq([])
    end
  end
end

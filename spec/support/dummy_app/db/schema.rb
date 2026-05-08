# frozen_string_literal: true

ActiveRecord::Schema.define(version: 2026_01_01_000000) do
  enable_extension "plpgsql" if connection.respond_to?(:enable_extension)

  create_table :users, force: :cascade do |t|
    t.string  :name
    t.string  :email
    t.boolean :active, default: false, null: false
    t.timestamps
  end
  add_index :users, :active
  add_index :users, :email, unique: true

  create_table :orders, force: :cascade do |t|
    t.references :user, foreign_key: true
    t.integer    :total_cents, default: 0, null: false
    t.string     :status, default: "pending", null: false
    t.timestamps
  end
  add_index :orders, %i[user_id created_at]
end

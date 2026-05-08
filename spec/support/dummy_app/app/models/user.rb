# frozen_string_literal: true

class User < ActiveRecord::Base
  has_many :orders

  scope :active,            -> { where(active: true) }
  scope :recently_seen,     -> { where("updated_at > ?", 7.days.ago) }
  scope :with_recent_orders, lambda {
    joins(:orders).where("orders.created_at > ?", 30.days.ago).distinct
  }
end

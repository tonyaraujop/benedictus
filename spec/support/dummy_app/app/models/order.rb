# frozen_string_literal: true

class Order < ActiveRecord::Base
  belongs_to :user

  scope :pending, -> { where(status: "pending") }
  scope :recent,  -> { where("created_at > ?", 30.days.ago) }
end

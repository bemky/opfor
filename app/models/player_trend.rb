# A snapshot of Sleeper's trending add/drop counts for a player. This is the
# closest thing the public API gives us to league-wide demand, so the bid
# model will lean on it heavily.
class PlayerTrend < ApplicationRecord
  TYPES = %w[add drop].freeze

  belongs_to :player

  validates :trend_type, inclusion: { in: TYPES }
  validates :captured_at, presence: true

  scope :adds, -> { where(trend_type: "add") }
  scope :drops, -> { where(trend_type: "drop") }
end

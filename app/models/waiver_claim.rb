# A predicted waiver claim: what we think a given team will bid on, for how
# much, and what they will drop to make room.
#
# These are forecasts of other managers' behaviour, not our own submissions --
# nothing here is sent back to Sleeper.
class WaiverClaim < ApplicationRecord
  belongs_to :league
  belongs_to :roster
  belongs_to :waiver_prediction_run
  belongs_to :add_player, class_name: "Player"
  belongs_to :drop_player, class_name: "Player", optional: true
  # What really happened, once waivers processed and the claim was matched.
  has_one :actual_waiver_claim, dependent: :nullify

  validates :week, :amount, :priority, presence: true
  validates :amount, numericality: { greater_than_or_equal_to: 0, only_integer: true }
  validates :priority, numericality: { greater_than: 0, only_integer: true }
  validates :priority, uniqueness: { scope: [ :waiver_prediction_run_id, :roster_id ] }

  scope :for_week, ->(week) { where(week: week) }
  scope :in_priority_order, -> { order(:priority) }
  scope :costliest_first, -> { order(amount: :desc) }
end

class Roster < ApplicationRecord
  belongs_to :league
  belongs_to :team, optional: true

  has_many :roster_players, dependent: :destroy
  has_many :players, through: :roster_players

  validates :sleeper_roster_id, presence: true,
            uniqueness: { scope: :league_id }

  scope :ordered, -> { order(wins: :desc, points_for: :desc) }

  def name
    team&.name || "Roster #{sleeper_roster_id}"
  end

  # What is left of this roster's season-long FAAB allowance.
  def faab_remaining
    return nil unless league.waiver_budget

    league.waiver_budget - waiver_budget_used
  end

  def record
    "#{wins}-#{losses}#{ties.positive? ? "-#{ties}" : ''}"
  end
end

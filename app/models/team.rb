# One manager's seat in one league. Sleeper calls these "league users"; the
# roster they own is a separate record.
class Team < ApplicationRecord
  belongs_to :league
  belongs_to :manager, optional: true
  has_one :roster, dependent: :nullify

  validates :sleeper_user_id, presence: true,
            uniqueness: { scope: :league_id }

  def name
    team_name.presence || display_name.presence || "Team #{sleeper_user_id}"
  end
end

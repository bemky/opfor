class League < ApplicationRecord
  FAAB_WAIVER_TYPE = 2

  has_many :teams, dependent: :destroy
  has_many :rosters, dependent: :destroy
  has_many :managers, through: :teams
  has_many :roster_players, through: :rosters
  has_many :rostered_players, through: :roster_players, source: :player
  has_many :league_projections, dependent: :delete_all

  validates :sleeper_league_id, presence: true, uniqueness: true

  scope :for_season, ->(season) { where(season: season.to_s) }

  def to_param
    sleeper_league_id
  end

  # Sleeper models FAAB as waiver_type 2. Anything else is rolling/reverse
  # waivers, where a bid prediction has nothing to predict.
  def faab?
    waiver_type == FAAB_WAIVER_TYPE
  end

  # Every active player in the player pool that nobody in this league rosters.
  def free_agents
    Player.active.where.not(id: roster_players.select(:player_id))
  end

  def display_name
    name.presence || "League #{sleeper_league_id}"
  end

  # Applies this league's own scoring to any Sleeper stat line.
  def scoring
    @scoring ||= LeagueScoring.new(scoring_settings)
  end
end

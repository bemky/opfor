class League < ApplicationRecord
  FAAB_WAIVER_TYPE = 2

  # Sleeper names flex slots by what they accept.
  FLEX_SLOTS = {
    "FLEX" => %w[RB WR TE],
    "WRRB_FLEX" => %w[RB WR],
    "WRRB_WRT" => %w[RB WR TE],
    "REC_FLEX" => %w[WR TE],
    "SUPER_FLEX" => %w[QB RB WR TE],
    "IDP_FLEX" => %w[DL LB DB]
  }.freeze

  # Slots that hold a player but never start one.
  NON_PLAYING_SLOTS = %w[BN IR TAXI].freeze

  has_many :teams, dependent: :destroy
  has_many :rosters, dependent: :destroy
  has_many :managers, through: :teams
  has_many :roster_players, through: :rosters
  has_many :rostered_players, through: :roster_players, source: :player
  has_many :league_projections, dependent: :delete_all
  has_many :league_players, dependent: :delete_all
  has_many :waiver_claims, dependent: :delete_all
  has_many :actual_waiver_claims, dependent: :delete_all
  has_many :waiver_prediction_runs, dependent: :destroy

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

  # The positions this league actually starts. A league with no K or DEF slot
  # should never be offered a kicker on the waiver board, however widely
  # rostered he is everywhere else.
  def eligible_positions
    slots = Array(roster_positions) - NON_PLAYING_SLOTS
    return Player::FANTASY_POSITIONS if slots.empty?

    slots.flat_map { |slot| FLEX_SLOTS[slot] || [ slot ] }.uniq
  end

  def display_name
    name.presence || "League #{sleeper_league_id}"
  end

  # Applies this league's own scoring to any Sleeper stat line.
  def scoring
    @scoring ||= LeagueScoring.new(scoring_settings)
  end

  # Sleeper's own league type (0 redraft, 1 keeper, 2 dynasty, and others),
  # which selects the ownership cohort. Named to stay clear of Rails' `type`.
  def sleeper_league_type
    settings["type"].to_i
  end

  # Inferred, not confirmed: Sleeper documents types 0 redraft, 1 keeper and
  # 2 dynasty, and the guillotine league we build against reports 3. Drives
  # the objective the bid model is asked to optimise, so it is worth
  # re-checking against another type 3 league before trusting it widely.
  GUILLOTINE_TYPE = 3

  def guillotine?
    sleeper_league_type == GUILLOTINE_TYPE
  end
end

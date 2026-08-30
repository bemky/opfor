# A player from Sleeper's global player dictionary, shared across leagues.
class Player < ApplicationRecord
  FANTASY_POSITIONS = %w[QB RB WR TE K DEF].freeze

  has_many :roster_players, dependent: :destroy
  has_many :rosters, through: :roster_players
  has_many :player_trends, dependent: :destroy
  has_many :player_projections, dependent: :destroy
  has_many :player_ownerships, dependent: :destroy
  has_many :league_projections, dependent: :destroy

  validates :sleeper_player_id, presence: true, uniqueness: true

  scope :active, -> { where(active: true) }
  # Only players still clearing waivers in this league. A subquery rather
  # than a join, so it composes with .with_league_availability.
  scope :on_waivers_in, ->(league) {
    where(id: LeaguePlayer.where(league: league).clearing_waivers.select(:player_id))
  }
  scope :at_position, ->(position) { where(position: position) if position.present? }
  # search_rank is Sleeper's own popularity ordering; nils sort last.
  scope :by_search_rank, -> { order(Arel.sql("COALESCE(search_rank, 9999999)")) }

  # Joins one trend snapshot so a whole board of players can be ordered by
  # demand without an N+1. Exposes #trend_count on each row.
  scope :with_trend, ->(type: "add", lookback_hours: 24) {
    condition = sanitize_sql_array([
      "LEFT OUTER JOIN player_trends ON player_trends.player_id = players.id " \
      "AND player_trends.trend_type = ? AND player_trends.lookback_hours = ?",
      type, lookback_hours
    ])
    joins(condition).select("players.*", "player_trends.count AS trend_count")
  }

  # Requires .with_trend.
  scope :most_wanted_first, -> { order(Arel.sql("COALESCE(player_trends.count, 0) DESC")).by_search_rank }

  # Joins one league's scored projections. Exposes #next_week_points and
  # #rest_of_season_points on each row.
  scope :with_league_projection, ->(league) {
    condition = sanitize_sql_array([
      "LEFT OUTER JOIN league_projections ON league_projections.player_id = players.id " \
      "AND league_projections.league_id = ?", league.id
    ])
    joins(condition).select(
      "league_projections.next_week_points AS next_week_points",
      "league_projections.rest_of_season_points AS rest_of_season_points",
      "league_projections.rest_of_season_estimated AS rest_of_season_estimated"
    )
  }

  # Joins this league's per-player state, for the waiver clear time.
  # Exposes #waiver_clears_at on each row.
  scope :with_league_availability, ->(league) {
    condition = sanitize_sql_array([
      "LEFT OUTER JOIN league_players ON league_players.player_id = players.id " \
      "AND league_players.league_id = ?", league.id
    ])
    joins(condition).select("league_players.waiver_clears_at AS waiver_clears_at")
  }

  # Joins Sleeper's roster% / start% for one week and cohort. Exposes
  # #owned_pct and #started_pct on each row.
  scope :with_ownership, ->(season:, week:, league_type: 0, season_type: "regular") {
    condition = sanitize_sql_array([
      "LEFT OUTER JOIN player_ownerships ON player_ownerships.player_id = players.id " \
      "AND player_ownerships.season = ? AND player_ownerships.season_type = ? " \
      "AND player_ownerships.week = ? AND player_ownerships.league_type = ?",
      season.to_s, season_type, week, league_type
    ])
    joins(condition).select(
      "player_ownerships.owned AS owned_pct",
      "player_ownerships.started AS started_pct"
    )
  }

  # Both require .with_ownership.
  scope :most_rostered_first, -> {
    order(Arel.sql("COALESCE(player_ownerships.owned, -1) DESC")).by_search_rank
  }
  scope :most_started_first, -> {
    order(Arel.sql("COALESCE(player_ownerships.started, -1) DESC")).by_search_rank
  }

  # Both require .with_league_projection. Unprojected players sort last
  # rather than dropping out of the board.
  scope :best_next_week_first, -> {
    order(Arel.sql("COALESCE(league_projections.next_week_points, -1) DESC")).by_search_rank
  }
  scope :best_rest_of_season_first, -> {
    order(Arel.sql("COALESCE(league_projections.rest_of_season_points, -1) DESC")).by_search_rank
  }

  def name
    full_name.presence || [ first_name, last_name ].compact_blank.join(" ").presence || sleeper_player_id
  end

  def injured?
    injury_status.present?
  end

  # Present only on rows loaded through .with_trend.
  def trend_count
    has_attribute?(:trend_count) ? self[:trend_count].to_i : nil
  end

  # Present only on rows loaded through .with_league_projection.
  def next_week_points
    self[:next_week_points]&.to_f if has_attribute?(:next_week_points)
  end

  def rest_of_season_points
    self[:rest_of_season_points]&.to_f if has_attribute?(:rest_of_season_points)
  end

  # Present only on rows loaded through .with_league_availability.
  def waiver_clears_at
    return nil unless has_attribute?(:waiver_clears_at)

    value = self[:waiver_clears_at]
    value.is_a?(String) ? Time.zone.parse(value) : value
  end

  # Unrostered players are either on waivers -- a claim costs a sealed FAAB
  # bid -- or plain free agents, who cost nothing. The clear time is what
  # separates them, and it lapses on its own.
  def on_waivers?
    waiver_clears_at.present? && waiver_clears_at.future?
  end

  # Present only on rows loaded through .with_ownership.
  def owned_pct
    self[:owned_pct]&.to_f if has_attribute?(:owned_pct)
  end

  def started_pct
    self[:started_pct]&.to_f if has_attribute?(:started_pct)
  end

  # Rostered but benched: high means the market is stashing rather than
  # starting him, which is a cheaper player to win.
  def stashed_pct
    return nil if owned_pct.nil? || started_pct.nil?

    owned_pct - started_pct
  end

  def rest_of_season_estimated?
    has_attribute?(:rest_of_season_estimated) && ActiveModel::Type::Boolean.new.cast(self[:rest_of_season_estimated])
  end

  def trending_adds(lookback_hours: 24)
    player_trends.find_by(trend_type: "add", lookback_hours: lookback_hours)&.count
  end
end

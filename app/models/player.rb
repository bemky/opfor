# A player from Sleeper's global player dictionary, shared across leagues.
class Player < ApplicationRecord
  FANTASY_POSITIONS = %w[QB RB WR TE K DEF].freeze

  has_many :roster_players, dependent: :destroy
  has_many :rosters, through: :roster_players
  has_many :player_trends, dependent: :destroy

  validates :sleeper_player_id, presence: true, uniqueness: true

  scope :active, -> { where(active: true) }
  scope :fantasy_relevant, -> { where(position: FANTASY_POSITIONS) }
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

  def trending_adds(lookback_hours: 24)
    player_trends.find_by(trend_type: "add", lookback_hours: lookback_hours)&.count
  end
end

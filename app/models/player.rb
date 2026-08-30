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

  def name
    full_name.presence || [ first_name, last_name ].compact_blank.join(" ").presence || sleeper_player_id
  end

  def injured?
    injury_status.present?
  end

  def trending_adds(lookback_hours: 24)
    player_trends.find_by(trend_type: "add", lookback_hours: lookback_hours)&.count
  end
end

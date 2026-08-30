# Per-league state for one player, as Sleeper's GraphQL league_players
# returns it. Only players with some state exist here -- a couple of dozen
# rows per league, not the whole pool.
class LeaguePlayer < ApplicationRecord
  belongs_to :league
  belongs_to :player

  # A stale waiver_clears_at hangs around after someone picks the player up,
  # so "on waivers" always means unrostered *and* still clearing.
  scope :clearing_waivers, -> { where(waiver_clears_at: Time.current..) }

  def on_waivers?
    waiver_clears_at.present? && waiver_clears_at.future?
  end
end

# What share of Sleeper leagues roster and start a player, in a given week.
#
# Unlike PlayerTrend -- which counts adds *after* they happen -- this is a
# level rather than a flow, so it is readable at the moment bids are due
# rather than only once waivers have processed.
class PlayerOwnership < ApplicationRecord
  belongs_to :player

  validates :season, presence: true
  validates :week, presence: true

  scope :for_period, ->(season, week, league_type: 0, season_type: "regular") {
    where(season: season.to_s, week: week, league_type: league_type, season_type: season_type)
  }

  # The most recent week we hold for a cohort. The board joins on this rather
  # than on the calendar week, so a league still shows numbers when the
  # current week's snapshot has not been taken yet.
  def self.latest_week(season:, league_type: 0, season_type: "regular")
    where(season: season.to_s, league_type: league_type, season_type: season_type).maximum(:week)
  end

  # Rostered but not started: the share of leagues holding a player on the
  # bench. A high number means he is being stashed rather than relied on.
  def stashed
    return nil if owned.nil? || started.nil?

    owned - started
  end
end

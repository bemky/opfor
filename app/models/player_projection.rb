# One projection row from Sleeper, league-agnostic: the raw stat line plus
# Sleeper's own precomputed formats. Synced once and shared by every league.
class PlayerProjection < ApplicationRecord
  # Sleeper's full-season row has a null week; 0 stands in for it here so the
  # column can stay NOT NULL and sit in the unique index.
  SEASON_ROW_WEEK = 0
  REGULAR_SEASON_WEEKS = (1..18).freeze

  belongs_to :player

  validates :season, presence: true
  validates :week, presence: true

  scope :weekly, -> { where.not(week: SEASON_ROW_WEEK) }
  scope :season_totals, -> { where(week: SEASON_ROW_WEEK) }
  scope :for_season, ->(season, season_type: "regular") {
    where(season: season.to_s, season_type: season_type)
  }
  scope :for_week, ->(season, week, season_type: "regular") {
    for_season(season, season_type: season_type).where(week: week)
  }
  # This week onward, for a rest-of-season total.
  scope :from_week, ->(season, week, season_type: "regular") {
    for_season(season, season_type: season_type).weekly.where(week: week..)
  }

  def self.weeks_remaining(week)
    REGULAR_SEASON_WEEKS.count { |candidate| candidate >= week }
  end

  def season_row?
    week == SEASON_ROW_WEEK
  end
end

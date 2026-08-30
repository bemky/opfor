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

  # The NFL bye schedule, as nfl_team => week, for one season.
  #
  # A bye cannot be read from a missing row: Sleeper still returns a row for
  # every player on an idle team, just with an empty stat line. `game_id` is
  # the tell -- it is set on every row belonging to a team that plays, third
  # stringers included, and null on all of them when the team is off.
  # `opponent` looks like it would do the same job and does not: Sleeper fills
  # it in only for the players it actually projects.
  #
  # A week a team has no rows for at all is missing data, not a week off, so
  # only teams seen playing somewhere in the season are considered.
  def self.bye_weeks(season:, season_type: "regular")
    counts = weekly.for_season(season, season_type: season_type)
                   .joins(:player).where.not(players: { nfl_team: nil })
                   .group("players.nfl_team", :week)
                   .pluck(Arel.sql("players.nfl_team"),
                          Arel.sql("player_projections.week"),
                          Arel.sql("COUNT(player_projections.game_id)"),
                          Arel.sql("COUNT(*)"))

    plays = counts.each_with_object({}) do |(team, _week, scheduled, total), seen|
      seen[team] ||= !idle?(scheduled, total)
    end

    counts.each_with_object({}) do |(team, week, scheduled, total), byes|
      next unless idle?(scheduled, total) && plays[team]

      byes[team] = week if byes[team].nil? || week < byes[team]
    end
  end

  # Players carry the team they are on *now*, while a projection row carries
  # the one they were on that week, so a team that was off can still show a
  # stray scheduled row for somebody who has since signed there. A bye is
  # therefore a lopsided majority rather than an absolute: on a week a team
  # really plays, every row it has carries a game id.
  def self.idle?(scheduled, total)
    total.positive? && scheduled < total / 2.0
  end
  private_class_method :idle?

  def self.weeks_remaining(week)
    REGULAR_SEASON_WEEKS.count { |candidate| candidate >= week }
  end

  def season_row?
    week == SEASON_ROW_WEEK
  end
end

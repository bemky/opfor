# A player's projected points *in one league's scoring*, for the upcoming
# week and for the rest of the regular season.
#
# Derived entirely from PlayerProjection and the league's scoring_settings,
# so it can be rebuilt from scratch at any time. It exists so the free-agent
# board -- and later the bid model, which needs league-scored points for every
# rostered player too -- can sort in SQL instead of in Ruby.
class LeagueProjection < ApplicationRecord
  belongs_to :league
  belongs_to :player

  validates :season, presence: true
  validates :week, presence: true

  scope :for_season, ->(season) { where(season: season.to_s) }
end

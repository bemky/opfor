# Applies one league's scoring_settings to a projected (or actual) stat line.
#
# Sleeper has no league-scored projection endpoint, but its scoring_settings
# keys line up exactly with the stat keys on a projection row, so a league's
# points are just the dot product of the two. Verified against Sleeper's own
# numbers to the rounding digit -- see test/models/league_scoring_test.rb.
class LeagueScoring
  attr_reader :settings

  def initialize(settings)
    @settings = (settings || {}).transform_values(&:to_f)
  end

  # Only keys present on both sides count. A projection carries stats no
  # league scores (pass_att, pass_sack, the adp_* fields), and a league
  # carries rules for stats a given player will never post (a QB has no
  # pts_allow_*). Note that a rule explicitly set to 0.0 -- leagues really do
  # score raw fumbles at zero while penalising fum_lost -- is a rule that
  # exists and contributes nothing, not a missing one.
  def points_for(stats)
    return 0.0 if stats.blank?

    stats = stats.transform_keys(&:to_s)
    (stats.keys & settings.keys).sum { |key| stats[key].to_f * settings[key] }
  end

  # The per-key breakdown, largest absolute contribution first. Handy in the
  # console when a projected total looks wrong.
  def breakdown(stats)
    stats = (stats || {}).transform_keys(&:to_s)

    (stats.keys & settings.keys)
      .map { |key| [ key, stats[key].to_f, settings[key], stats[key].to_f * settings[key] ] }
      .sort_by { |(_, _, _, points)| -points.abs }
  end

  def scores?(stat_key)
    settings.key?(stat_key.to_s)
  end
end

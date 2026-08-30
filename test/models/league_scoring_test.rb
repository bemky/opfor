require "test_helper"

class LeagueScoringTest < ActiveSupport::TestCase
  # Captured from the live API: Sleeper's week 1 2026 projection for Jaxson
  # Dart (player 12508), and the scoring settings of a real custom league,
  # "JLL Gully One" (1398362691894042624). The league scores completions,
  # penalises incompletions and awards rushing first downs, so its total
  # (22.33) is nowhere near Sleeper's own pts_ppr for the same row (21.61).
  # That gap is the point: this asserts we apply *league* scoring, not a
  # format that happens to agree with PPR.
  DART_WEEK_1_STATS = {
    "adp_dd_ppr" => 59.0, "bonus_rush_td_qb" => 0.46, "cmp_pct" => 62.54,
    "def_fum_td" => 0.0, "fum" => 0.41, "fum_lost" => 0.18, "gp" => 1.0,
    "pass_2pt" => 0.08, "pass_att" => 32.4, "pass_cmp" => 20.26,
    "pass_cmp_40p" => 0.4, "pass_fd" => 22.3, "pass_inc" => 12.14,
    "pass_int" => 0.75, "pass_int_td" => 0.0, "pass_sack" => 2.59,
    "pass_td" => 1.43, "pass_yd" => 222.95, "pos_adp_dd_ppr" => 5.0,
    "pts_half_ppr" => 21.61, "pts_ppr" => 21.61, "pts_std" => 21.61,
    "rush_2pt" => 0.03, "rush_40p" => 0.06, "rush_att" => 5.7,
    "rush_fd" => 2.86, "rush_td" => 0.46, "rush_yd" => 28.57
  }.freeze

  JLL_GULLY_ONE_SCORING = {
    "blk_kick" => 2.0, "def_st_ff" => 1.0, "def_st_fum_rec" => 1.0,
    "def_st_td" => 6.0, "def_td" => 6.0, "ff" => 1.0, "fgm_0_19" => 3.0,
    "fgm_20_29" => 3.0, "fgm_30_39" => 3.0, "fgm_40_49" => 4.0,
    "fgm_50_59" => 5.0, "fgm_60p" => 6.0, "fgmiss" => -1.0, "fum" => 0.0,
    "fum_lost" => -2.0, "fum_rec" => 2.0, "fum_rec_td" => 6.0, "int" => 2.0,
    "pass_2pt" => 2.0, "pass_cmp" => 0.5, "pass_inc" => -1.0,
    "pass_int" => -2.0, "pass_td" => 6.0, "pass_yd" => 0.04,
    "pts_allow_0" => 10.0, "pts_allow_14_20" => 1.0, "pts_allow_1_6" => 7.0,
    "pts_allow_21_27" => 0.0, "pts_allow_28_34" => -1.0,
    "pts_allow_35p" => -4.0, "pts_allow_7_13" => 4.0, "rec" => 1.0,
    "rec_2pt" => 2.0, "rec_td" => 6.0, "rec_yd" => 0.1, "rush_2pt" => 2.0,
    "rush_fd" => 1.0, "rush_td" => 6.0, "rush_yd" => 0.1, "sack" => 1.0,
    "safe" => 2.0, "st_ff" => 1.0, "st_fum_rec" => 1.0, "st_td" => 6.0,
    "xpm" => 1.0, "xpmiss" => -1.0
  }.freeze

  test "reproduces Sleeper's own league-scored total" do
    scoring = LeagueScoring.new(JLL_GULLY_ONE_SCORING)

    assert_in_delta 22.325, scoring.points_for(DART_WEEK_1_STATS), 0.001
    assert_equal 22.33, scoring.points_for(DART_WEEK_1_STATS).round(2)
  end

  test "league scoring differs from Sleeper's precomputed PPR total" do
    scoring = LeagueScoring.new(JLL_GULLY_ONE_SCORING)

    assert_not_equal DART_WEEK_1_STATS["pts_ppr"], scoring.points_for(DART_WEEK_1_STATS).round(2)
  end

  test "reproduces Sleeper's pts_ppr when the settings are standard PPR" do
    ppr = { "rec" => 1.0, "rec_yd" => 0.1, "rec_td" => 6.0, "rush_yd" => 0.1,
            "rush_td" => 6.0, "fum_lost" => -2.0, "rec_2pt" => 2.0, "rush_2pt" => 2.0,
            "pass_yd" => 0.04, "pass_td" => 4.0, "pass_int" => -1.0 }
    stats = { "rec" => 5.0, "rec_yd" => 62.0, "rec_td" => 0.5, "rush_yd" => 4.0,
              "fum_lost" => 0.1, "pass_att" => 0.0 }

    # 5 + 6.2 + 3 + 0.4 - 0.2
    assert_in_delta 14.4, LeagueScoring.new(ppr).points_for(stats), 0.001
  end

  test "a rule explicitly set to zero is a rule, not a missing one" do
    scoring = LeagueScoring.new(JLL_GULLY_ONE_SCORING)

    assert scoring.scores?("fum")
    assert_equal 0.0, scoring.settings["fum"]
    # 0.41 raw fumbles must contribute nothing rather than falling through to
    # some default penalty.
    assert_in_delta 0.0, LeagueScoring.new(JLL_GULLY_ONE_SCORING).points_for("fum" => 10.0), 0.001
  end

  test "stats with no scoring rule are ignored" do
    scoring = LeagueScoring.new("rec" => 1.0)

    assert_in_delta 3.0, scoring.points_for("rec" => 3.0, "pass_sack" => 99.0), 0.001
  end

  test "scoring rules with no matching stat contribute nothing" do
    scoring = LeagueScoring.new("rec" => 1.0, "pts_allow_0" => 10.0, "fgm_50_59" => 5.0)

    assert_in_delta 3.0, scoring.points_for("rec" => 3.0), 0.001
  end

  test "handles blank stats and blank settings" do
    assert_equal 0.0, LeagueScoring.new(nil).points_for("rec" => 5.0)
    assert_equal 0.0, LeagueScoring.new("rec" => 1.0).points_for(nil)
    assert_equal 0.0, LeagueScoring.new("rec" => 1.0).points_for({})
  end

  test "breakdown explains the total, largest contribution first" do
    scoring = LeagueScoring.new(JLL_GULLY_ONE_SCORING)

    rows = scoring.breakdown(DART_WEEK_1_STATS)

    assert_equal "pass_inc", rows.first[0]
    assert_in_delta(-12.14, rows.first[3], 0.001)
    assert_in_delta 22.325, rows.sum { |row| row[3] }, 0.001
  end

  test "league exposes its own scoring" do
    league = leagues(:faab)
    league.update!(scoring_settings: { "rec" => 0.5, "rec_yd" => 0.1 })

    assert_in_delta 3.0, league.reload.scoring.points_for("rec" => 4.0, "rec_yd" => 10.0), 0.001
  end
end

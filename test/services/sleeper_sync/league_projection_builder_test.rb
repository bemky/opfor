require "test_helper"

module SleeperSync
  class LeagueProjectionBuilderTest < ActiveSupport::TestCase
    setup do
      @league = leagues(:faab)
      # Half a point per reception, a tenth per yard.
      @league.update!(scoring_settings: { "rec" => 0.5, "rec_yd" => 0.1, "rec_td" => 6.0 })
    end

    def projection(player, week, stats, season: "2025")
      PlayerProjection.create!(player: player, season: season, season_type: "regular",
                               week: week, stats: stats)
    end

    test "scores next week in the league's own settings" do
      projection(players(:free_wr), 3, { "rec" => 6.0, "rec_yd" => 80.0, "rec_td" => 1.0 })

      LeagueProjectionBuilder.new.call(@league, week: 3)

      row = @league.league_projections.sole
      # 3 + 8 + 6
      assert_equal 17.0, row.next_week_points.to_f
      assert_equal players(:free_wr), row.player
      assert_equal 3, row.week
    end

    test "the same projection scores differently in a different league" do
      projection(players(:free_wr), 3, { "rec" => 6.0, "rec_yd" => 80.0 })
      ppr = leagues(:rolling)
      ppr.update!(season: "2025", scoring_settings: { "rec" => 1.0, "rec_yd" => 0.1 })

      LeagueProjectionBuilder.new.call(@league, week: 3)
      LeagueProjectionBuilder.new.call(ppr, week: 3)

      assert_equal 11.0, @league.league_projections.sole.next_week_points.to_f
      assert_equal 14.0, ppr.league_projections.sole.next_week_points.to_f
    end

    test "rest of season sums the remaining weeks and ignores earlier ones" do
      projection(players(:free_wr), 2, { "rec_yd" => 999.0 })
      projection(players(:free_wr), 3, { "rec_yd" => 100.0 })
      projection(players(:free_wr), 4, { "rec_yd" => 50.0 })

      LeagueProjectionBuilder.new.call(@league, week: 3)

      row = @league.league_projections.sole
      assert_equal 15.0, row.rest_of_season_points.to_f
      assert_not row.rest_of_season_estimated
    end

    test "the season total row is excluded from the rest-of-season sum" do
      projection(players(:free_wr), 3, { "rec_yd" => 100.0 })
      projection(players(:free_wr), PlayerProjection::SEASON_ROW_WEEK, { "rec_yd" => 9000.0 })

      LeagueProjectionBuilder.new.call(@league, week: 3)

      assert_equal 10.0, @league.league_projections.sole.rest_of_season_points.to_f
    end

    test "prorates the season total when no weekly rows remain" do
      # Sleeper stops publishing weekly numbers for fringe players, so a
      # player with only a season row still gets a rest-of-season estimate.
      projection(players(:free_wr), PlayerProjection::SEASON_ROW_WEEK, { "rec_yd" => 1800.0 })

      LeagueProjectionBuilder.new.call(@league, week: 10)

      row = @league.league_projections.sole
      # 180 points over 18 weeks, 9 weeks left.
      assert_equal 90.0, row.rest_of_season_points.to_f
      assert row.rest_of_season_estimated
      assert_nil row.next_week_points
    end

    test "weekly rows win over the season row when both exist" do
      projection(players(:free_wr), 18, { "rec_yd" => 100.0 })
      projection(players(:free_wr), PlayerProjection::SEASON_ROW_WEEK, { "rec_yd" => 9999.0 })

      LeagueProjectionBuilder.new.call(@league, week: 18)

      row = @league.league_projections.sole
      assert_equal 10.0, row.rest_of_season_points.to_f
      assert_not row.rest_of_season_estimated
    end

    test "rebuilding updates in place" do
      projection(players(:free_wr), 3, { "rec_yd" => 100.0 })
      LeagueProjectionBuilder.new.call(@league, week: 3)

      PlayerProjection.for_week("2025", 3).update_all(stats: { "rec_yd" => 200.0 })

      assert_no_difference -> { LeagueProjection.count } do
        LeagueProjectionBuilder.new.call(@league, week: 3)
      end

      assert_equal 20.0, @league.league_projections.sole.next_week_points.to_f
    end

    test "players who drop out of the projection set are cleared" do
      projection(players(:free_wr), 3, { "rec_yd" => 100.0 })
      stale = projection(players(:rostered_rb), 3, { "rec_yd" => 50.0 })
      LeagueProjectionBuilder.new.call(@league, week: 3)
      assert_equal 2, @league.league_projections.count

      stale.destroy!
      LeagueProjectionBuilder.new.call(@league, week: 3)

      assert_equal [ players(:free_wr) ], @league.league_projections.map(&:player)
    end

    test "returns the number of players scored" do
      projection(players(:free_wr), 3, { "rec_yd" => 100.0 })
      projection(players(:rostered_rb), 3, { "rec_yd" => 50.0 })

      assert_equal 2, LeagueProjectionBuilder.new.call(@league, week: 3)
    end

    test "projections from another season are ignored" do
      projection(players(:free_wr), 3, { "rec_yd" => 100.0 }, season: "2024")

      assert_equal 0, LeagueProjectionBuilder.new.call(@league, week: 3)
    end
  end
end

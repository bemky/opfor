require "test_helper"

module SleeperSync
  class ProjectionSyncTest < ActiveSupport::TestCase
    setup do
      @client = StubProjectionsClient.new
      @client.weekly_payloads = {
        1 => [
          StubProjectionsClient.row("4034", { "rush_yd" => 80.0, "rush_td" => 0.6,
                                              "pts_ppr" => 14.2, "pts_half_ppr" => 12.1,
                                              "pts_std" => 10.0, "gp" => 1.0 }),
          StubProjectionsClient.row("5849", { "rec" => 5.0, "rec_yd" => 61.0, "pts_ppr" => 11.1 }),
          # Sleeper returns a row per known player, most with nothing in them.
          StubProjectionsClient.row("1234", {}),
          StubProjectionsClient.row("not-a-player-we-store", { "rec" => 3.0 })
        ],
        2 => [ StubProjectionsClient.row("4034", { "rush_yd" => 70.0, "pts_ppr" => 9.0 }) ]
      }
      @client.season_payload = [
        StubProjectionsClient.row("4034", { "rush_yd" => 1200.0, "pts_ppr" => 240.0, "gp" => 17.0 })
      ]
    end

    test "stores weekly rows plus the season total" do
      written = ProjectionSync.new(client: @client).call(season: "2026", from_week: 1)

      # 2 usable week-1 rows + 1 week-2 row + 1 season row.
      assert_equal 4, written
      assert_equal 1, PlayerProjection.season_totals.count
      assert_equal 3, PlayerProjection.weekly.count
    end

    test "requests every week from the given one through the end of the season" do
      ProjectionSync.new(client: @client).call(season: "2026", from_week: 15)

      assert_equal [ 15, 16, 17, 18 ], @client.weeks_requested
    end

    test "keeps the raw stat line and Sleeper's precomputed formats" do
      ProjectionSync.new(client: @client).call(season: "2026", from_week: 1)

      row = PlayerProjection.for_week("2026", 1).find_by(player: players(:rostered_rb))
      assert_equal 80.0, row.stats["rush_yd"]
      assert_equal 14.2, row.pts_ppr.to_f
      assert_equal 12.1, row.pts_half_ppr.to_f
      assert_equal 1.0, row.games.to_f
      assert_not_nil row.source_updated_at
    end

    test "keeps the game id, so a bye can be told from a missing projection" do
      @client.weekly_payloads[2] = [
        StubProjectionsClient.row("4034", { "adp_dd_ppr" => 1000.0 }, game_id: nil)
      ]
      ProjectionSync.new(client: @client).call(season: "2026", from_week: 1)

      assert_equal "202610425", PlayerProjection.for_week("2026", 1)
                                                .find_by(player: players(:rostered_rb)).game_id
      assert_nil PlayerProjection.for_week("2026", 2)
                                 .find_by(player: players(:rostered_rb)).game_id
    end

    test "skips rows with an empty stat line" do
      ProjectionSync.new(client: @client).call(season: "2026", from_week: 1)

      assert_not PlayerProjection.exists?(player: players(:retired_te))
    end

    test "skips players we do not store" do
      assert_no_difference -> { Player.count } do
        ProjectionSync.new(client: @client).call(season: "2026", from_week: 1)
      end
    end

    test "the season row lands on week 0" do
      ProjectionSync.new(client: @client).call(season: "2026", from_week: 1)

      row = PlayerProjection.season_totals.sole
      assert_equal PlayerProjection::SEASON_ROW_WEEK, row.week
      assert row.season_row?
      assert_equal 240.0, row.pts_ppr.to_f
    end

    test "re-running overwrites rather than duplicating" do
      ProjectionSync.new(client: @client).call(season: "2026", from_week: 1)
      @client.weekly_payloads[1] = [
        StubProjectionsClient.row("4034", { "rush_yd" => 95.0, "pts_ppr" => 16.0 })
      ]

      assert_no_difference -> { PlayerProjection.where(week: 1).count } do
        ProjectionSync.new(client: @client).call(season: "2026", from_week: 1)
      end

      row = PlayerProjection.for_week("2026", 1).find_by(player: players(:rostered_rb))
      assert_equal 95.0, row.stats["rush_yd"]
    end

    test "different seasons coexist" do
      ProjectionSync.new(client: @client).call(season: "2026", from_week: 18)
      ProjectionSync.new(client: @client).call(season: "2025", from_week: 18)

      assert_equal 1, PlayerProjection.for_season("2026").season_totals.count
      assert_equal 1, PlayerProjection.for_season("2025").season_totals.count
    end
  end
end

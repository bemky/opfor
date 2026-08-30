require "test_helper"

module SleeperSync
  class LeagueSyncTest < ActiveSupport::TestCase
    setup do
      @client = StubSleeperClient.new
      @client.leagues_payload = [
        { "league_id" => "1000000000000000009", "name" => "Fresh League", "season" => "2025",
          "season_type" => "regular", "sport" => "nfl", "status" => "in_season",
          "total_rosters" => 12, "draft_id" => "77", "previous_league_id" => "66",
          "roster_positions" => %w[QB RB RB WR WR TE FLEX K DEF BN],
          "scoring_settings" => { "rec" => 1.0 },
          "settings" => { "waiver_type" => 2, "waiver_budget" => 200,
                          "waiver_day_of_week" => 2, "waiver_clear_days" => 1 } }
      ]
    end

    test "upsert lifts the waiver rules out of settings" do
      league = LeagueSync.new(client: @client).upsert(@client.leagues_payload.first)

      assert_equal "Fresh League", league.name
      assert_equal "2025", league.season
      assert league.faab?
      assert_equal 200, league.waiver_budget
      assert_equal 2, league.waiver_day_of_week
      assert_equal 1, league.waiver_clear_days
      assert_equal 1.0, league.scoring_settings["rec"]
      assert_includes league.roster_positions, "FLEX"
    end

    test "upsert updates the existing league in place" do
      payload = @client.leagues_payload.first.merge("league_id" => leagues(:faab).sleeper_league_id)

      assert_no_difference -> { League.count } do
        LeagueSync.new(client: @client).upsert(payload)
      end

      assert_equal "Fresh League", leagues(:faab).reload.name
    end

    test "sync_for_manager creates the leagues and pulls their rosters" do
      manager = managers(:ben)

      leagues = LeagueSync.new(client: @client).sync_for_manager(manager)

      assert_equal [ "1000000000000000009" ], leagues.map(&:sleeper_league_id)
      assert @client.called?(:league_users)
      assert @client.called?(:league_rosters)
      assert_not_nil manager.reload.leagues_synced_at
    end

    test "sync_for_manager defaults the season to Sleeper's current state" do
      LeagueSync.new(client: @client).sync_for_manager(managers(:ben))

      season = @client.calls.find { |call| call.first == :leagues_for_user }[2]
      assert_equal "2025", season
    end

    test "sync_by_id returns nil when Sleeper has no such league" do
      assert_nil LeagueSync.new(client: @client).sync_by_id("missing")
    end
  end
end

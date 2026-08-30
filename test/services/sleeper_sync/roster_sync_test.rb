require "test_helper"

module SleeperSync
  class RosterSyncTest < ActiveSupport::TestCase
    setup do
      @league = leagues(:faab)
      @client = StubSleeperClient.new
      @client.users_payload = [
        { "user_id" => "200000000000000001", "username" => "benehmke", "display_name" => "benehmke",
          "avatar" => "abc", "is_owner" => true, "metadata" => { "team_name" => "Opfor" } },
        { "user_id" => "200000000000000003", "display_name" => "Newcomer", "metadata" => {} }
      ]
      @client.rosters_payload = [
        { "roster_id" => 1, "owner_id" => "200000000000000001",
          "players" => [ "4034", "5849" ], "starters" => [ "4034" ], "reserve" => [], "taxi" => nil,
          "settings" => { "wins" => 4, "losses" => 0, "ties" => 0, "fpts" => 500, "fpts_decimal" => 25,
                          "fpts_against" => 400, "fpts_against_decimal" => 5,
                          "waiver_budget_used" => 42, "waiver_position" => 3, "total_moves" => 7 } },
        { "roster_id" => 3, "owner_id" => nil, "players" => [], "settings" => {} }
      ]
    end

    test "creates teams for every league user and links their manager" do
      RosterSync.new(client: @client).call(@league)

      newcomer = @league.teams.find_by(sleeper_user_id: "200000000000000003")
      assert_equal "Newcomer", newcomer.display_name
      assert_equal "Newcomer", newcomer.manager.display_name
    end

    test "updates the existing team rather than duplicating it" do
      assert_no_difference -> { @league.teams.where(sleeper_user_id: "200000000000000001").count } do
        RosterSync.new(client: @client).call(@league)
      end

      assert_equal "Opfor", teams(:ben).reload.team_name
      assert teams(:ben).is_owner
    end

    test "writes roster standings, points and FAAB spend" do
      RosterSync.new(client: @client).call(@league)
      roster = @league.rosters.find_by(sleeper_roster_id: 1)

      assert_equal 4, roster.wins
      assert_equal BigDecimal("500.25"), roster.points_for
      assert_equal BigDecimal("400.05"), roster.points_against
      assert_equal 42, roster.waiver_budget_used
      assert_equal 58, roster.faab_remaining
      assert_equal teams(:ben), roster.team
    end

    test "keeps rosters that have no owner" do
      RosterSync.new(client: @client).call(@league)
      orphan = @league.rosters.find_by(sleeper_roster_id: 3)

      assert_nil orphan.team
      assert_equal "Roster 3", orphan.name
    end

    test "syncs roster players and marks starters" do
      RosterSync.new(client: @client).call(@league)
      roster = @league.rosters.find_by(sleeper_roster_id: 1)

      assert_equal [ players(:free_wr), players(:rostered_rb) ].sort_by(&:id),
                   roster.players.sort_by(&:id)
      assert roster.roster_players.find_by(player: players(:rostered_rb)).starter
      assert_not roster.roster_players.find_by(player: players(:free_wr)).starter
    end

    test "dropped players are removed from the roster" do
      @client.rosters_payload.first["players"] = [ "5849" ]
      @client.rosters_payload.first["starters"] = [ "5849" ]

      RosterSync.new(client: @client).call(@league)
      roster = @league.rosters.find_by(sleeper_roster_id: 1)

      assert_equal [ players(:free_wr) ], roster.players.to_a
      assert_includes @league.reload.free_agents, players(:rostered_rb)
    end

    test "unknown player ids are skipped" do
      @client.rosters_payload.first["players"] = [ "4034", "does-not-exist" ]

      RosterSync.new(client: @client).call(@league)

      assert_equal [ players(:rostered_rb) ], @league.rosters.find_by(sleeper_roster_id: 1).players.to_a
    end

    test "stamps rosters_synced_at" do
      assert_nil @league.rosters_synced_at

      RosterSync.new(client: @client).call(@league)

      assert_not_nil @league.reload.rosters_synced_at
    end

    test "running twice is idempotent" do
      RosterSync.new(client: @client).call(@league)

      assert_no_difference [ -> { Roster.count }, -> { RosterPlayer.count }, -> { Team.count } ] do
        RosterSync.new(client: @client).call(@league)
      end
    end
  end
end

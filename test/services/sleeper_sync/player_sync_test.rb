require "test_helper"

module SleeperSync
  class PlayerSyncTest < ActiveSupport::TestCase
    setup do
      @client = StubSleeperClient.new
      @client.players_payload = {
        "4034" => { "player_id" => "4034", "first_name" => "Rostered", "last_name" => "Back",
                    "full_name" => "Rostered Back", "position" => "RB", "team" => "SF",
                    "fantasy_positions" => [ "RB" ], "search_rank" => 5, "age" => 29,
                    "injury_status" => "Questionable", "active" => true },
        "9999" => { "player_id" => "9999", "first_name" => "New", "last_name" => "Guy",
                    "position" => "WR", "fantasy_positions" => [ "WR" ], "active" => true },
        "8888" => { "player_id" => "8888", "first_name" => "Offensive", "last_name" => "Lineman",
                    "position" => "OT", "fantasy_positions" => [], "active" => true }
      }
      Player.update_all(updated_at: 3.days.ago)
    end

    test "imports fantasy-relevant players and skips the rest" do
      count = PlayerSync.new(client: @client).call

      assert_equal 2, count
      assert Player.exists?(sleeper_player_id: "9999")
      assert_not Player.exists?(sleeper_player_id: "8888")
    end

    test "updates existing players in place" do
      assert_difference -> { Player.count }, 1 do
        PlayerSync.new(client: @client).call
      end

      player = players(:rostered_rb).reload
      assert_equal "SF", player.nfl_team
      assert_equal "Questionable", player.injury_status
      assert player.injured?
    end

    test "fills in a missing full name" do
      PlayerSync.new(client: @client).call

      assert_equal "New Guy", Player.find_by(sleeper_player_id: "9999").full_name
    end

    test "skips the download when the local copy is fresh" do
      Player.update_all(updated_at: Time.current)

      assert_equal 0, PlayerSync.new(client: @client).call
      assert_not @client.called?(:players)
    end

    test "force re-downloads a fresh copy" do
      Player.update_all(updated_at: Time.current)

      assert_equal 2, PlayerSync.new(client: @client).call(force: true)
    end

    test "sync_trends snapshots counts for known players" do
      @client.trending_payload = [
        { "player_id" => "5849", "count" => 9000 },
        { "player_id" => "not-imported", "count" => 5 }
      ]

      assert_equal 1, PlayerSync.new(client: @client).sync_trends

      assert_equal 9000, players(:free_wr).reload.trending_adds
    end

    test "sync_trends overwrites the previous snapshot instead of stacking rows" do
      @client.trending_payload = [ { "player_id" => "5849", "count" => 12 } ]

      assert_no_difference -> { PlayerTrend.count } do
        PlayerSync.new(client: @client).sync_trends
      end

      assert_equal 12, players(:free_wr).reload.trending_adds
    end
  end
end

require "test_helper"

module SleeperSync
  class ImportTest < ActiveSupport::TestCase
    setup do
      @client = StubSleeperClient.new
      @client.user_payload = { "user_id" => "300000000000000001", "username" => "newcomer",
                               "display_name" => "Newcomer", "avatar" => "xyz" }
      @client.leagues_payload = [
        { "league_id" => "1000000000000000009", "name" => "Fresh League", "season" => "2025",
          "sport" => "nfl", "total_rosters" => 1,
          "settings" => { "waiver_type" => 2, "waiver_budget" => 100 } }
      ]
      @client.users_payload = [ @client.user_payload.merge("metadata" => { "team_name" => "Newbies" }) ]
      @client.rosters_payload = [
        { "roster_id" => 1, "owner_id" => "300000000000000001", "players" => [ "4034" ],
          "starters" => [ "4034" ], "settings" => { "waiver_budget_used" => 10 } }
      ]
    end

    test "manager import walks user, leagues, teams and rosters" do
      manager = Import.new(client: @client).manager("newcomer")

      assert_equal "Newcomer", manager.name
      league = manager.leagues.reload.sole
      assert_equal "Fresh League", league.name
      assert_equal "Newbies", league.teams.sole.name
      assert_equal 90, league.rosters.sole.faab_remaining
    end

    test "manager import leaves the free-agent pool without the rostered player" do
      manager = Import.new(client: @client).manager("newcomer")
      league = manager.leagues.reload.sole

      assert_not_includes league.free_agents, players(:rostered_rb)
      assert_includes league.free_agents, players(:free_wr)
    end

    test "manager import returns nil for an unknown username" do
      @client.user_payload = nil

      assert_nil Import.new(client: @client).manager("nobody")
      assert_not @client.called?(:leagues_for_user)
    end

    test "league refresh re-pulls settings, rosters and trends" do
      @client.league_payloads = {
        leagues(:faab).sleeper_league_id =>
          { "league_id" => leagues(:faab).sleeper_league_id, "name" => "Renamed",
            "season" => "2025", "settings" => { "waiver_type" => 2, "waiver_budget" => 250 } }
      }
      @client.users_payload = []
      @client.rosters_payload = []

      league = Import.new(client: @client).league(leagues(:faab))

      assert_equal "Renamed", league.name
      assert_equal 250, league.waiver_budget
      assert_equal 2, @client.call_count(:trending_players)
    end
  end
end

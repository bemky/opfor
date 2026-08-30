require "test_helper"

module SleeperSync
  class LeaguePlayerSyncTest < ActiveSupport::TestCase
    setup do
      @league = leagues(:faab)
      @clears_at = 2.days.from_now.change(usec: 0)
      @client = StubGraphClient.new([
        StubGraphClient.row("5849", { "waiver_clears_at" => @clears_at.to_i }),
        StubGraphClient.row("4034", { "last_added" => 3.days.ago.to_i }),
        StubGraphClient.row("unknown-player", { "waiver_clears_at" => @clears_at.to_i })
      ])
    end

    test "stores the waiver clear time" do
      written = LeaguePlayerSync.new(client: @client).call(@league)

      assert_equal 2, written
      row = @league.league_players.find_by(player: players(:free_wr))
      assert_equal @clears_at, row.waiver_clears_at
      assert row.on_waivers?
    end

    test "reads seconds and milliseconds correctly from the same blob" do
      # Sleeper mixes units: waiver_clears_at is seconds,
      # last_substituted_as_starter is milliseconds.
      started = 1.hour.ago.change(usec: 0)
      @client.league_players_payload = [
        StubGraphClient.row("5849", { "waiver_clears_at" => @clears_at.to_i,
                                      "last_substituted_as_starter" => (started.to_f * 1000).to_i })
      ]

      LeaguePlayerSync.new(client: @client).call(@league)
      row = @league.league_players.sole

      assert_equal @clears_at, row.waiver_clears_at
      assert_in_delta started.to_i, row.last_started_at.to_i, 1
    end

    test "keeps the raw settings blob" do
      LeaguePlayerSync.new(client: @client).call(@league)

      assert_equal @clears_at.to_i,
                   @league.league_players.find_by(player: players(:free_wr)).settings["waiver_clears_at"]
    end

    test "a clear time in the past is not on waivers" do
      @client.league_players_payload = [
        StubGraphClient.row("5849", { "waiver_clears_at" => 1.hour.ago.to_i })
      ]

      LeaguePlayerSync.new(client: @client).call(@league)

      assert_not @league.league_players.sole.on_waivers?
      assert_empty LeaguePlayer.clearing_waivers
    end

    test "skips players we do not store" do
      assert_no_difference -> { Player.count } do
        LeaguePlayerSync.new(client: @client).call(@league)
      end
    end

    test "state that stops being returned is dropped" do
      LeaguePlayerSync.new(client: @client).call(@league)
      assert_equal 2, @league.league_players.count

      @client.league_players_payload = [ StubGraphClient.row("4034", { "last_added" => 1.day.ago.to_i }) ]
      LeaguePlayerSync.new(client: @client).call(@league)

      assert_equal [ players(:rostered_rb) ], @league.league_players.map(&:player)
    end

    test "re-running updates in place" do
      LeaguePlayerSync.new(client: @client).call(@league)
      later = 5.days.from_now.change(usec: 0)
      @client.league_players_payload = [
        StubGraphClient.row("5849", { "waiver_clears_at" => later.to_i }),
        StubGraphClient.row("4034", { "last_added" => 3.days.ago.to_i })
      ]

      assert_no_difference -> { LeaguePlayer.count } do
        LeaguePlayerSync.new(client: @client).call(@league)
      end

      assert_equal later, @league.league_players.find_by(player: players(:free_wr)).waiver_clears_at
    end

    test "an empty payload writes nothing" do
      assert_equal 0, LeaguePlayerSync.new(client: StubGraphClient.new).call(@league)
    end

    test "state is scoped to the league" do
      LeaguePlayerSync.new(client: @client).call(@league)

      assert_equal 0, leagues(:rolling).league_players.count
    end
  end
end

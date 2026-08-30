require "test_helper"

class LeaguesControllerTest < ActionDispatch::IntegrationTest
  setup do
    @league = leagues(:faab)
    @client = StubSleeperClient.new
    SleeperSync.client = @client
  end

  teardown { SleeperSync.client = nil }

  test "show lists every roster with its remaining FAAB" do
    get league_path(@league)

    assert_response :success
    assert_select "td", text: "Opfor"
    assert_select ".faab", text: /\$65/
  end

  test "show lists free agents and not rostered players" do
    get league_path(@league)

    assert_select "td", text: "Free Receiver"
    assert_select "td", text: "Rostered Back", count: 0
  end

  test "show filters free agents by position" do
    get league_path(@league, position: "RB")

    assert_response :success
    assert_select "td", text: "Free Receiver", count: 0
  end

  test "show orders free agents by trending adds" do
    other = Player.create!(sleeper_player_id: "7777", full_name: "Quiet Guy",
                           position: "WR", active: true, search_rank: 3)

    get league_path(@league)

    body = response.body
    assert_operator body.index("Free Receiver"), :<, body.index(other.full_name)
  end

  test "refresh re-syncs the league from Sleeper" do
    @client.league_payloads = {
      @league.sleeper_league_id => { "league_id" => @league.sleeper_league_id,
                                     "name" => "Renamed", "season" => "2025",
                                     "settings" => { "waiver_type" => 2, "waiver_budget" => 250 } }
    }

    post refresh_league_path(@league)

    assert_redirected_to league_path(@league)
    assert_equal "Renamed", @league.reload.name
  end

  test "refresh reports a Sleeper outage instead of blowing up" do
    def @client.league(*) = raise(Sleeper::ConnectionError, "timed out")

    post refresh_league_path(@league)

    assert_redirected_to league_path(@league)
    assert_match "Could not reach Sleeper", flash[:alert]
  end
end

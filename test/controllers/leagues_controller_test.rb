require "test_helper"

class LeaguesControllerTest < ActionDispatch::IntegrationTest
  setup do
    @league = leagues(:faab)
    @client = StubSleeperClient.new
    SleeperSync.client = @client
    SleeperSync.research_client = StubResearchClient.new
  end

  teardown do
    SleeperSync.client = nil
    SleeperSync.research_client = nil
  end

  test "the overview shows the league's headline numbers" do
    get league_path(@league)

    assert_response :success
    assert_select "h2", text: "The Opfor League"
    assert_select ".card h3", text: "2"
  end

  test "the overview lists the waiver settings" do
    get league_path(@league)

    assert_select "td", text: "FAAB bidding"
    assert_select "td", text: "$100"
  end

  test "the overview links to the teams and free agent pages" do
    get league_path(@league)

    assert_select "nav.tabs a.on", text: "Overview"
    assert_select "nav.tabs a[href=?]", league_teams_path(@league), text: "Teams"
    assert_select "nav.tabs a[href=?]", league_free_agents_path(@league), text: "Free agents"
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

  test "refresh returns to the page it was triggered from" do
    post refresh_league_path(@league), headers: { "HTTP_REFERER" => league_free_agents_url(@league) }

    assert_redirected_to league_free_agents_url(@league)
  end

  test "refresh reports a Sleeper outage instead of blowing up" do
    def @client.league(*) = raise(Sleeper::ConnectionError, "timed out")

    post refresh_league_path(@league)

    assert_redirected_to league_path(@league)
    assert_match "Could not reach Sleeper", flash[:alert]
  end

  test "an unknown league 404s" do
    get league_path("nope")

    assert_response :not_found
  end
end

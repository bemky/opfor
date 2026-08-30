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

  test "show orders free agents by trending adds when asked" do
    other = Player.create!(sleeper_player_id: "7777", full_name: "Quiet Guy",
                           position: "WR", active: true, search_rank: 3)

    get league_path(@league, sort: "trending")

    assert_ordered "Free Receiver", other.full_name
  end

  test "free agents are ranked by next week's projected points by default" do
    quiet = create_free_agent("Quiet Guy")
    project(players(:free_wr), next_week: 4.0, ros: 90.0)
    project(quiet, next_week: 19.5, ros: 20.0)

    get league_path(@league)

    assert_ordered "Quiet Guy", "Free Receiver"
    assert_select "a.on", text: "Next week"
  end

  test "free agents can be ranked by rest-of-season points" do
    quiet = create_free_agent("Quiet Guy")
    project(players(:free_wr), next_week: 4.0, ros: 90.0)
    project(quiet, next_week: 19.5, ros: 20.0)

    get league_path(@league, sort: "ros")

    assert_ordered "Free Receiver", "Quiet Guy"
    assert_select "a.on", text: "Rest of season"
  end

  test "an unknown sort falls back to next week" do
    get league_path(@league, sort: "vibes")

    assert_response :success
    assert_select "a.on", text: "Next week"
  end

  test "projected points are shown in the league's own scoring" do
    project(players(:free_wr), next_week: 17.4, ros: 88.2)

    get league_path(@league)

    assert_select "td", text: "17.4"
    assert_select "td", text: "88.2"
  end

  test "unprojected free agents still appear, ranked last" do
    project(players(:free_wr), next_week: 12.0, ros: 40.0)
    create_free_agent("Quiet Guy")

    get league_path(@league)

    assert_ordered "Free Receiver", "Quiet Guy"
    assert_select "td", text: "—"
  end

  test "an estimated rest-of-season figure is flagged" do
    project(players(:free_wr), next_week: nil, ros: 55.0, estimated: true)

    get league_path(@league, sort: "ros")

    assert_select "td", text: /55\.0\*/
  end

  test "free agents can be ranked by Sleeper-wide roster percentage" do
    quiet = create_free_agent("Quiet Guy")
    own(players(:free_wr), owned: 12.5, started: 4.0)
    own(quiet, owned: 76.4, started: 51.2)

    get league_path(@league, sort: "owned")

    assert_ordered "Quiet Guy", "Free Receiver"
    assert_select "a.on", text: "Rostered %"
    assert_select "td", text: "76.4%"
  end

  test "free agents can be ranked by started percentage" do
    stash = create_free_agent("Bench Stash")
    own(players(:free_wr), owned: 60.0, started: 55.0)
    own(stash, owned: 90.0, started: 10.0)

    get league_path(@league, sort: "started")

    assert_ordered "Free Receiver", "Bench Stash"
    assert_select "a.on", text: "Started %"
  end

  test "ownership is matched to the league's own cohort" do
    own(players(:free_wr), owned: 12.5, started: 4.0, league_type: 2)

    get league_path(@league, sort: "owned")

    # The league is type 0, so a dynasty-cohort row must not be shown.
    assert_select "td", text: "12.5%", count: 0
  end

  test "the board falls back to the latest snapshot week we hold" do
    own(players(:free_wr), owned: 30.0, started: 10.0, week: 1)
    own(players(:free_wr), owned: 44.0, started: 22.0, week: 4)

    get league_path(@league, sort: "owned")

    assert_select "td", text: "44.0%"
    assert_select "td", text: "30.0%", count: 0
  end

  test "players the league cannot start are kept off the board" do
    @league.update!(roster_positions: %w[QB RB WR WR FLEX BN])
    kicker = create_free_agent("Kick Ername", position: "K")
    own(kicker, owned: 99.9, started: 99.0)
    own(players(:free_wr), owned: 10.0, started: 2.0)

    get league_path(@league, sort: "owned")

    # Rostered in nearly every Sleeper league, but there is no K slot here.
    assert_select "td", text: "Kick Ername", count: 0
    assert_select "td", text: "Free Receiver"
  end

  test "position filters offer only the positions the league starts" do
    @league.update!(roster_positions: %w[QB RB WR WR FLEX BN])

    get league_path(@league)

    assert_select ".filters a", text: "TE"
    assert_select ".filters a", text: "K", count: 0
  end

  test "the position filter keeps the chosen sort" do
    get league_path(@league, position: "WR", sort: "ros")

    assert_response :success
    assert_select "a.on", text: "Rest of season"
    assert_select "a.on", text: "WR"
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

  private

  def create_free_agent(name, position: "WR", search_rank: 500)
    Player.create!(sleeper_player_id: name.parameterize, full_name: name,
                   position: position, active: true, search_rank: search_rank)
  end

  def project(player, next_week:, ros:, estimated: false)
    LeagueProjection.create!(league: @league, player: player, season: @league.season,
                             week: 1, next_week_points: next_week,
                             rest_of_season_points: ros,
                             rest_of_season_estimated: estimated,
                             computed_at: Time.current)
  end

  def own(player, owned:, started:, week: 1, league_type: 0)
    PlayerOwnership.create!(player: player, season: @league.season, season_type: "regular",
                            week: week, league_type: league_type, owned: owned,
                            started: started, captured_at: Time.current)
  end

  def assert_ordered(first, second)
    body = response.body
    assert_operator body.index(first), :<, body.index(second),
                    "expected #{first.inspect} to appear before #{second.inspect}"
  end
end

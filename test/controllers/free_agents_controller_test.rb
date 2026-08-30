require "test_helper"

class FreeAgentsControllerTest < ActionDispatch::IntegrationTest
  setup { @league = leagues(:faab) }

  test "lists free agents and not rostered players" do
    get league_free_agents_path(@league)

    assert_response :success
    assert_select "td", text: "Free Receiver"
    assert_select "td", text: "Rostered Back", count: 0
  end

  test "filters free agents by position" do
    get league_free_agents_path(@league, position: "RB")

    assert_response :success
    assert_select "td", text: "Free Receiver", count: 0
  end

  test "ranks by next week's projected points by default" do
    quiet = create_free_agent("Quiet Guy")
    project(players(:free_wr), next_week: 4.0, ros: 90.0)
    project(quiet, next_week: 19.5, ros: 20.0)

    get league_free_agents_path(@league)

    assert_ordered "Quiet Guy", "Free Receiver"
    assert_select "a.on", text: "Next week"
  end

  test "ranks by rest-of-season points" do
    quiet = create_free_agent("Quiet Guy")
    project(players(:free_wr), next_week: 4.0, ros: 90.0)
    project(quiet, next_week: 19.5, ros: 20.0)

    get league_free_agents_path(@league, sort: "ros")

    assert_ordered "Free Receiver", "Quiet Guy"
    assert_select "a.on", text: "Rest of season"
  end

  test "ranks by Sleeper-wide roster percentage" do
    quiet = create_free_agent("Quiet Guy")
    own(players(:free_wr), owned: 12.5, started: 4.0)
    own(quiet, owned: 76.4, started: 51.2)

    get league_free_agents_path(@league, sort: "owned")

    assert_ordered "Quiet Guy", "Free Receiver"
    assert_select "a.on", text: "Rostered %"
    assert_select "td", text: "76.4%"
  end

  test "ranks by started percentage" do
    stash = create_free_agent("Bench Stash")
    own(players(:free_wr), owned: 60.0, started: 55.0)
    own(stash, owned: 90.0, started: 10.0)

    get league_free_agents_path(@league, sort: "started")

    assert_ordered "Free Receiver", "Bench Stash"
    assert_select "a.on", text: "Started %"
  end

  test "ranks by trending adds" do
    other = create_free_agent("Quiet Guy", search_rank: 3)

    get league_free_agents_path(@league, sort: "trending")

    assert_ordered "Free Receiver", other.full_name
  end

  test "an unknown sort falls back to next week" do
    get league_free_agents_path(@league, sort: "vibes")

    assert_response :success
    assert_select "a.on", text: "Next week"
  end

  test "projected points are shown in the league's own scoring" do
    project(players(:free_wr), next_week: 17.4, ros: 88.2)

    get league_free_agents_path(@league)

    assert_select "td", text: "17.4"
    assert_select "td", text: "88.2"
  end

  test "unprojected free agents still appear, ranked last" do
    project(players(:free_wr), next_week: 12.0, ros: 40.0)
    create_free_agent("Quiet Guy")

    get league_free_agents_path(@league)

    assert_ordered "Free Receiver", "Quiet Guy"
    assert_select "td", text: "—"
  end

  test "an estimated rest-of-season figure is flagged" do
    project(players(:free_wr), next_week: nil, ros: 55.0, estimated: true)

    get league_free_agents_path(@league, sort: "ros")

    assert_select "td", text: /55\.0\*/
  end

  test "ownership is matched to the league's own cohort" do
    own(players(:free_wr), owned: 12.5, started: 4.0, league_type: 2)

    get league_free_agents_path(@league, sort: "owned")

    assert_select "td", text: "12.5%", count: 0
  end

  test "falls back to the latest snapshot week we hold" do
    own(players(:free_wr), owned: 30.0, started: 10.0, week: 1)
    own(players(:free_wr), owned: 44.0, started: 22.0, week: 4)

    get league_free_agents_path(@league, sort: "owned")

    assert_select "td", text: "44.0%"
    assert_select "td", text: "30.0%", count: 0
  end

  test "players the league cannot start are kept off the board" do
    @league.update!(roster_positions: %w[QB RB WR WR FLEX BN])
    kicker = create_free_agent("Kick Ername", position: "K")
    own(kicker, owned: 99.9, started: 99.0)
    own(players(:free_wr), owned: 10.0, started: 2.0)

    get league_free_agents_path(@league, sort: "owned")

    assert_select "td", text: "Kick Ername", count: 0
    assert_select "td", text: "Free Receiver"
  end

  test "position filters offer only the positions the league starts" do
    @league.update!(roster_positions: %w[QB RB WR WR FLEX BN])

    get league_free_agents_path(@league)

    assert_select ".filters a", text: "TE"
    assert_select ".filters a", text: "K", count: 0
  end

  test "the position filter keeps the chosen sort" do
    get league_free_agents_path(@league, position: "WR", sort: "ros")

    assert_response :success
    assert_select "a.on", text: "Rest of season"
    assert_select "a.on", text: "WR"
  end

  test "shows at most twenty free agents per page" do
    25.times { |i| create_free_agent("Filler #{i}", search_rank: 1000 + i) }

    get league_free_agents_path(@league)

    assert_select "tbody tr", count: 20
  end

  test "the second page continues where the first left off" do
    25.times { |i| create_free_agent("Filler #{i}", search_rank: 1000 + i) }

    get league_free_agents_path(@league)
    first_page = css_select("tbody tr td:first-child").map(&:text)

    get league_free_agents_path(@league, page: 2)
    second_page = css_select("tbody tr td:first-child").map(&:text)

    assert_equal 6, second_page.size
    assert_empty first_page & second_page
  end

  test "reports the range and total" do
    25.times { |i| create_free_agent("Filler #{i}", search_rank: 1000 + i) }

    get league_free_agents_path(@league, page: 2)

    assert_select ".pagination p", /Showing 21.26 of 26/
  end

  test "pagination links keep the position filter and sort" do
    25.times { |i| create_free_agent("Filler #{i}", search_rank: 1000 + i) }

    get league_free_agents_path(@league, sort: "owned", position: "WR")

    assert_select ".pages a[href=?]",
                  league_free_agents_path(@league, position: "WR", sort: "owned", page: 2)
  end

  test "changing the sort returns to the first page" do
    get league_free_agents_path(@league, page: 2)

    assert_select ".filters a[href=?]", league_free_agents_path(@league, sort: "owned")
  end

  test "a page beyond the end clamps to the last page" do
    get league_free_agents_path(@league, page: 999)

    assert_response :success
    assert_select ".pagination p", /Showing 1.1 of 1/
  end

  test "an unparseable page falls back to the first" do
    get league_free_agents_path(@league, page: "banana")

    assert_response :success
    assert_select ".pagination p", /Showing 1/
  end

  test "no page controls when everything fits on one page" do
    get league_free_agents_path(@league)

    assert_select ".pagination p", /of 1\b/
    assert_select ".pages", count: 0
  end

  test "the missing-projections notice does not depend on the current page" do
    25.times { |i| create_free_agent("Filler #{i}", search_rank: 1000 + i) }
    project(players(:free_wr), next_week: 10.0, ros: 40.0)

    get league_free_agents_path(@league, page: 2)

    assert_select "p", text: /No projections stored yet/, count: 0
  end

  test "an unrostered player with a future clear time shows as on waivers" do
    waivers(players(:free_wr), clears_at: 2.days.from_now)

    get league_free_agents_path(@league)

    assert_select "td .tag.waivers", text: "Waivers"
    assert_select "td", text: /in 2 days/
  end

  test "a player with no clear time shows as a free agent" do
    get league_free_agents_path(@league)

    assert_select "td .tag", text: "Free agent"
    assert_select ".tag.waivers", count: 0
  end

  test "a clear time in the past shows as a free agent" do
    waivers(players(:free_wr), clears_at: 1.hour.ago)

    get league_free_agents_path(@league)

    assert_select "td .tag", text: "Free agent"
    assert_select ".tag.waivers", count: 0
  end

  test "waiver state from another league does not leak in" do
    LeaguePlayer.create!(league: leagues(:rolling), player: players(:free_wr),
                         waiver_clears_at: 2.days.from_now, settings: {})

    get league_free_agents_path(@league)

    assert_select ".tag.waivers", count: 0
  end

  test "waiver and free agent players stay on one list" do
    waivers(players(:free_wr), clears_at: 2.days.from_now)
    create_free_agent("Plain Guy")

    get league_free_agents_path(@league)

    assert_select "tbody tr", count: 2
    assert_select ".tag.waivers", count: 1
  end

  test "marks the free agents tab as current" do
    get league_free_agents_path(@league)

    assert_select "nav.tabs a.on", text: "Free agents"
  end

  test "an unknown league 404s" do
    get league_free_agents_path("nope")

    assert_response :not_found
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

  def waivers(player, clears_at:)
    LeaguePlayer.create!(league: @league, player: player,
                         waiver_clears_at: clears_at, settings: {})
  end

  def assert_ordered(first, second)
    body = response.body
    assert_operator body.index(first), :<, body.index(second),
                    "expected #{first.inspect} to appear before #{second.inspect}"
  end
end

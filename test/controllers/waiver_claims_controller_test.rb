require "test_helper"

class WaiverClaimsControllerTest < ActionDispatch::IntegrationTest
  setup { @league = leagues(:faab) }

  def claim(amount: 30, week: 1, priority: 1, roster: rosters(:ben))
    WaiverClaim.create!(league: @league, roster: roster, add_player: players(:free_wr),
                        drop_player: players(:rostered_rb), week: week, amount: amount,
                        priority: priority, set_on: Date.new(2026, 9, 1),
                        rationale: "Needs a receiver.", model: "sonnet",
                        generated_at: Time.current)
  end

  test "lists predicted claims costliest first" do
    claim(amount: 10)
    claim(amount: 50, roster: rosters(:rival))

    get league_waiver_claims_path(@league)

    assert_response :success
    bids = css_select("tbody tr td.faab").map { |cell| cell.text.strip }
    assert_equal [ "$50", "$10" ], bids
  end

  test "shows the reasoning" do
    claim

    get league_waiver_claims_path(@league)

    assert_select "td", text: "Needs a receiver."
  end

  test "explains itself when there are no predictions and nobody is on waivers" do
    get league_waiver_claims_path(@league)

    assert_response :success
    assert_select "p", /Nobody is on waivers/
  end

  test "points at the rake task when players are on waivers but unpredicted" do
    LeaguePlayer.create!(league: @league, player: players(:free_wr),
                         waiver_clears_at: 2.days.from_now, settings: {})

    get league_waiver_claims_path(@league)

    assert_select "code", /waivers:predict/
  end

  test "filters by week when more than one has been predicted" do
    claim(week: 1, amount: 10)
    claim(week: 2, amount: 90)

    get league_waiver_claims_path(@league, week: 2)

    assert_select "td", text: "$90"
    assert_select "td", text: "$10", count: 0
  end

  test "marks the predicted bids tab as current" do
    get league_waiver_claims_path(@league)

    assert_select "nav.tabs a.on", text: "Predicted bids"
  end
end

require "test_helper"

class WaiverClaimsControllerTest < ActionDispatch::IntegrationTest
  setup { @league = leagues(:faab) }

  def run_for(week: 1, status: "completed", started_at: Time.current, **attrs)
    WaiverPredictionRun.create!(league: @league, week: week, status: status,
                                started_at: started_at,
                                finished_at: (Time.current if status != "running"),
                                **attrs)
  end

  def claim(run, amount: 30, priority: 1, roster: rosters(:ben))
    WaiverClaim.create!(league: @league, roster: roster, waiver_prediction_run: run,
                        add_player: players(:free_wr), drop_player: players(:rostered_rb),
                        week: run.week, amount: amount, priority: priority,
                        set_on: Date.new(2026, 9, 1), rationale: "Needs a receiver.",
                        model: "sonnet", generated_at: Time.current)
  end

  def put_on_waivers(player = players(:free_wr))
    LeaguePlayer.create!(league: @league, player: player,
                         waiver_clears_at: 2.days.from_now, settings: {})
  end

  test "lists the newest finished run's claims, costliest first" do
    run = run_for(teams_predicted: 2, claims_count: 2, cost_usd: 0.8, model: "sonnet")
    claim(run, amount: 10)
    claim(run, amount: 50, roster: rosters(:rival))

    get league_waiver_claims_path(@league)

    assert_response :success
    assert_equal [ "$50", "$10" ], css_select("tbody tr td.faab").map { |c| c.text.strip }
  end

  test "shows what the run cost and which model produced it" do
    run = run_for(teams_predicted: 2, claims_count: 1, cost_usd: 0.79,
                  model: "gemini-2.5-flash", prompt_tokens: 240_000, output_tokens: 8_000)
    claim(run)

    get league_waiver_claims_path(@league)

    assert_select ".run-bar", /\$0\.79/
    assert_select ".run-bar", /gemini-2\.5-flash/
    assert_select ".run-bar", /248k tokens/
  end

  test "an unpriced model reports tokens and says the cost is unknown" do
    run = run_for(teams_predicted: 2, claims_count: 1, cost_usd: nil,
                  model: "gemini-3.5-flash-lite", prompt_tokens: 240_000, output_tokens: 8_000)
    claim(run)

    get league_waiver_claims_path(@league)

    assert_select ".run-bar", /cost unknown/
    assert_select ".run-bar", /248k tokens/
    # Never a falsely precise zero.
    assert_select ".run-bar", text: /\$0\.00/, count: 0
  end

  test "a half-finished run is never shown as the current picture" do
    finished = run_for(teams_predicted: 2)
    claim(finished, amount: 10)
    in_flight = run_for(status: "running", started_at: 1.minute.ago)
    claim(in_flight, amount: 999, roster: rosters(:rival))

    get league_waiver_claims_path(@league)

    assert_equal [ "$10" ], css_select("tbody tr td.faab").map { |c| c.text.strip }
  end

  test "a run in flight is reported and the button is disabled" do
    put_on_waivers
    run_for(status: "running", started_at: 1.minute.ago)

    get league_waiver_claims_path(@league)

    assert_select ".tag.waivers", text: "Running"
    assert_select "button[disabled]"
    assert_select "meta[http-equiv=?]", "refresh"
  end

  test "the button is offered once nothing is running" do
    put_on_waivers

    get league_waiver_claims_path(@league)

    assert_select "button", text: "Predict bids"
    assert_select "button[disabled]", count: 0
    assert_select "meta[http-equiv=?]", "refresh", count: 0
  end

  test "the button is disabled when nobody is on waivers" do
    get league_waiver_claims_path(@league)

    assert_select "button[disabled]"
    assert_select "p", /Nobody is on waivers/
  end

  test "a failed run says so" do
    run_for(status: "failed", error: "claude did not answer within 180s")

    get league_waiver_claims_path(@league)

    assert_select ".run-bar", /did not answer/
  end

  test "a run where every team failed explains itself instead of showing nothing" do
    put_on_waivers
    run_for(status: "failed", teams_total: 18, teams_failed: 18,
            error: "ConfigurationError: No gemini.api_key in Rails credentials")

    get league_waiver_claims_path(@league)

    assert_select ".error-detail", /No gemini.api_key/
    assert_select ".tag.injury", /18 of 18 failed/
    assert_select "p", /Every team failed/
    # And must not read like a week nobody has predicted yet.
    assert_select "p", text: /Hit Predict bids/, count: 0
  end

  test "partial failures are reported alongside the claims that landed" do
    run = run_for(teams_total: 18, teams_predicted: 17, teams_failed: 1,
                  cost_usd: 0.75, model: "gemini-2.5-flash",
                  error: "ResponseError: Quota exceeded")
    claim(run)

    get league_waiver_claims_path(@league)

    assert_select ".tag.injury", /1 of 18 failed/
    assert_select ".error-detail", /Quota exceeded/
    assert_select "tbody tr td.faab", text: "$30"
  end

  test "predict starts a run and queues every team" do
    put_on_waivers

    assert_enqueued_jobs @league.rosters.count, only: PredictTeamWaiverClaimsJob do
      post predict_league_waiver_claims_path(@league, week: 1)
    end

    assert_redirected_to league_waiver_claims_path(@league, week: 1)
    assert_match "Queued 2 teams", flash[:notice]
    assert WaiverPredictionRun.running.exists?(league: @league, week: 1)
  end

  test "a second predict while one is running does not start another" do
    put_on_waivers
    post predict_league_waiver_claims_path(@league, week: 1)

    assert_no_difference -> { WaiverPredictionRun.count } do
      assert_no_enqueued_jobs(only: PredictWaiverClaimsJob) do
        post predict_league_waiver_claims_path(@league, week: 1)
      end
    end

    assert_match "already going", flash[:notice]
  end

  test "filters by week" do
    week_one = run_for(week: 1)
    claim(week_one, amount: 10)
    week_two = run_for(week: 2)
    claim(week_two, amount: 90)

    get league_waiver_claims_path(@league, week: 2)

    assert_equal [ "$90" ], css_select("tbody tr td.faab").map { |c| c.text.strip }
  end

  def stored_context(run, roster: rosters(:ben), user: nil)
    team = run.waiver_prediction_teams.find_or_initialize_by(roster: roster)
    team.update!(
      system_prompt: "Answer with JSON only.",
      user_prompt: user || "Predict the claims.",
      context: (user ? {} : { "team" => { "name" => "Opfor" } })
    )
    team
  end

  test "each team card links to the context it was given" do
    run = run_for(teams_predicted: 2)
    claim(run)
    stored_context(run)

    get league_waiver_claims_path(@league)

    assert_select "a.context-link[href=?]",
                  context_league_waiver_claims_path(@league, roster_id: rosters(:ben).id, week: 1)
  end

  test "the context page shows the situation and the verbatim prompt" do
    run = run_for(teams_predicted: 2)
    claim(run)
    stored_context(run)

    get context_league_waiver_claims_path(@league, roster_id: rosters(:ben).id)

    assert_response :success
    assert_select "pre.prompt", /"name": "Opfor"/
    assert_select "pre.prompt", /Answer with JSON only/
    assert_select "pre.prompt", /Predict the claims/
  end

  test "the context page shows what the model answered" do
    run = run_for(teams_predicted: 2)
    claim(run, amount: 42)
    stored_context(run)

    get context_league_waiver_claims_path(@league, roster_id: rosters(:ben).id)

    assert_select "li", /\$42/
    assert_select "li", /Needs a receiver/
  end

  test "a team predicted to sit the week out still shows its context" do
    run = run_for(teams_predicted: 2)
    stored_context(run)

    get context_league_waiver_claims_path(@league, roster_id: rosters(:ben).id)

    assert_response :success
    assert_select "p", /predicted no claims/
  end

  test "a run with no stored context says so rather than erroring" do
    run_for(teams_predicted: 2)

    get context_league_waiver_claims_path(@league, roster_id: rosters(:ben).id)

    assert_redirected_to league_waiver_claims_path(@league, week: 1)
    assert_match "No stored context", flash[:alert]
  end

  test "an unparseable situation block does not break the page" do
    run = run_for(teams_predicted: 2)
    stored_context(run, user: "no json here at all")

    get context_league_waiver_claims_path(@league, roster_id: rosters(:ben).id)

    assert_response :success
    assert_select "p", /no parseable situation/
  end

  def team_row(run, roster:, status: "completed", **attrs)
    team = run.waiver_prediction_teams.find_by(roster: roster) ||
           run.waiver_prediction_teams.create!(roster: roster)
    team.update!(status: status, **attrs)
    team
  end

  test "every team is listed, whether it bid or not" do
    run = run_for(teams_predicted: 2)
    claim(run)
    team_row(run, roster: rosters(:ben), claims_count: 1, finished_at: Time.current)
    team_row(run, roster: rosters(:rival), claims_count: 0, finished_at: Time.current)

    get league_waiver_claims_path(@league)

    rows = css_select("h2:contains('Every team') + .panel tbody tr")
    assert_equal 2, rows.size
    assert_select ".panel", /Opfor/
    assert_select ".tag", text: "no bid"
    assert_select ".tag", text: "bid"
  end

  test "a queued team reads differently from one that chose not to bid" do
    run = WaiverPredictionRun.open_for(@league, week: 1)
    run.update!(status: "running", started_at: 1.minute.ago)

    get league_waiver_claims_path(@league)

    assert_select ".tag", text: "queued", count: 2
    assert_select ".tag", text: "no bid", count: 0
  end

  test "a running run reports how many teams are done" do
    run = WaiverPredictionRun.open_for(@league, week: 1)
    run.update!(status: "running", started_at: 1.minute.ago)
    team_row(run, roster: rosters(:ben), finished_at: Time.current)

    get league_waiver_claims_path(@league)

    assert_select ".run-bar", /1 of 2 teams done/
  end

  test "a team that failed shows its own reason" do
    run = run_for(teams_predicted: 1, teams_failed: 1)
    team_row(run, roster: rosters(:ben), finished_at: Time.current)
    team_row(run, roster: rosters(:rival), status: "failed",
                  error: "ResponseError: Quota exceeded", finished_at: Time.current)

    get league_waiver_claims_path(@league)

    assert_select ".tag.injury", text: "failed"
    assert_select "td.error-detail", /Quota exceeded/
  end

  test "only teams whose prompt was stored offer a context link" do
    run = run_for(teams_predicted: 2)
    team_row(run, roster: rosters(:ben), finished_at: Time.current)
    stored_context(run)
    team_row(run, roster: rosters(:rival), status: "pending")

    get league_waiver_claims_path(@league)

    assert_select "a.context-link", count: 1
  end

  test "marks the predicted bids tab as current" do
    get league_waiver_claims_path(@league)

    assert_select "nav.tabs a.on", text: "Predicted bids"
  end
end

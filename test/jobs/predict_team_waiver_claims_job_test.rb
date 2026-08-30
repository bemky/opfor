require "test_helper"

class PredictTeamWaiverClaimsJobTest < ActiveJob::TestCase
  setup do
    @league = leagues(:faab)
    @league.update!(roster_positions: %w[QB RB WR FLEX BN BN], settings: { "type" => 3 })
    LeagueProjection.create!(league: @league, player: players(:free_wr), season: @league.season,
                             week: 1, next_week_points: 14.0, computed_at: Time.current)
    LeaguePlayer.create!(league: @league, player: players(:free_wr),
                         waiver_clears_at: 2.days.from_now, settings: {})

    @run = WaiverPredictionRun.open_for(@league, week: 1)
    @team = @run.waiver_prediction_teams.find_by(roster: rosters(:ben))
    @other = @run.waiver_prediction_teams.find_by(roster: rosters(:rival))
  end

  def claiming_client(amount: 25)
    StubLlmClient.new(JSON.generate([
      { "add_player_id" => "5849", "amount" => amount, "priority" => 1 }
    ]))
  end

  test "predicts one team and records its result" do
    PredictTeamWaiverClaimsJob.predict(@team, client: claiming_client)

    @team.reload
    assert @team.completed?
    assert_equal 1, @team.claims_count
    assert_equal "stub", @team.model
    assert_equal 1_000, @team.prompt_tokens
    assert_equal 100, @team.output_tokens
    assert_not_nil @team.started_at
    assert_not_nil @team.finished_at
    assert_equal 1, @run.waiver_claims.where(roster: rosters(:ben)).count
  end

  test "leaves the other teams untouched" do
    PredictTeamWaiverClaimsJob.predict(@team, client: claiming_client)

    assert @other.reload.pending?
    assert_equal 0, @run.waiver_claims.where(roster: rosters(:rival)).count
  end

  test "a team predicted to sit out is completed, not failed" do
    PredictTeamWaiverClaimsJob.predict(@team, client: StubLlmClient.new("[]"))

    assert @team.reload.completed?
    assert_equal 0, @team.claims_count
  end

  test "re-predicting one team replaces only its own claims" do
    PredictTeamWaiverClaimsJob.predict(@team, client: claiming_client(amount: 25))
    PredictTeamWaiverClaimsJob.predict(@other, client: claiming_client(amount: 40))

    @team.update!(status: "pending")
    PredictTeamWaiverClaimsJob.predict(@team, client: claiming_client(amount: 60))

    assert_equal 60, @run.waiver_claims.find_by(roster: rosters(:ben)).amount
    assert_equal 40, @run.waiver_claims.find_by(roster: rosters(:rival)).amount
    assert_equal 2, @run.waiver_claims.count
  end

  test "a failure is recorded on the team rather than raised" do
    client = StubLlmClient.new("[]")
    client.error = Gemini::ConfigurationError.new("no key")

    PredictTeamWaiverClaimsJob.predict(@team, client: client)

    @team.reload
    assert @team.failed?
    assert_match "ConfigurationError: no key", @team.error
    assert_not_nil @team.finished_at
  end

  test "the prompt is stored even when the prediction fails" do
    client = StubLlmClient.new("[]")
    client.error = Gemini::ConfigurationError.new("no key")

    PredictTeamWaiverClaimsJob.predict(@team, client: client)

    assert_predicate @team.reload.user_prompt, :present?
  end

  test "the run stays open until every team has finished" do
    PredictTeamWaiverClaimsJob.predict(@team, client: claiming_client)

    assert @run.reload.running?, "one team done should not close the run"
  end

  test "the last team to finish closes the run" do
    PredictTeamWaiverClaimsJob.predict(@team, client: claiming_client)
    PredictTeamWaiverClaimsJob.predict(@other, client: claiming_client)

    @run.reload
    assert @run.completed?
    assert_equal 2, @run.teams_predicted
    assert_equal 2, @run.claims_count
    assert_equal 2_200, @run.total_tokens
  end

  test "a run whose every team failed is failed, with the reason" do
    client = StubLlmClient.new("[]")
    client.error = Gemini::ConfigurationError.new("no key")

    [ @team, @other ].each { |team| PredictTeamWaiverClaimsJob.predict(team, client: client) }

    @run.reload
    assert @run.failed?
    assert_equal 0, @run.teams_predicted
    assert_equal 2, @run.teams_failed
    assert_match "no key", @run.error
  end

  test "a partly failed run completes and reports both sides" do
    failing = StubLlmClient.new("[]")
    failing.error = Gemini::ConfigurationError.new("no key")

    PredictTeamWaiverClaimsJob.predict(@team, client: claiming_client)
    PredictTeamWaiverClaimsJob.predict(@other, client: failing)

    @run.reload
    assert @run.completed?
    assert_equal 1, @run.teams_predicted
    assert_equal 1, @run.teams_failed
    assert_match "no key", @run.error
  end

  test "an unpriced model leaves the run cost unknown rather than zero" do
    client = StubLlmClient.new("[]")
    client.define_singleton_method(:complete) do |prompt:, system: nil, schema: nil|
      Gemini::Response.new(text: "[]", model: "gemini-3.5-flash-lite", cost_usd: nil,
                           usage: { "promptTokenCount" => 500, "candidatesTokenCount" => 20 })
    end

    [ @team, @other ].each { |team| PredictTeamWaiverClaimsJob.predict(team, client: client) }

    assert_nil @run.reload.cost_usd, "unknown cost must not be recorded as free"
    assert_equal 1_040, @run.total_tokens
  end

  test "performing the queued job predicts the team" do
    Waivers.client = claiming_client

    perform_enqueued_jobs do
      PredictTeamWaiverClaimsJob.perform_later(@team)
    end

    assert @team.reload.completed?
    assert_equal 1, @team.claims_count
  ensure
    Waivers.client = nil
  end
end

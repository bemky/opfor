require "test_helper"

class PredictWaiverClaimsJobTest < ActiveJob::TestCase
  setup do
    @league = leagues(:faab)
    @league.update!(roster_positions: %w[QB RB WR FLEX BN BN], settings: { "type" => 3 })
    LeagueProjection.create!(league: @league, player: players(:free_wr), season: @league.season,
                             week: 1, next_week_points: 14.0, computed_at: Time.current)
  end

  def put_on_waivers(player)
    LeaguePlayer.create!(league: @league, player: player,
                         waiver_clears_at: 2.days.from_now, settings: {})
  end

  def new_run(week: 1)
    WaiverPredictionRun.create!(league: @league, week: week, started_at: Time.current)
  end

  def claiming_client(amount: 5)
    StubLlmClient.new(JSON.generate([
      { "add_player_id" => "5849", "amount" => amount, "priority" => 1 }
    ]))
  end

  test "predicts for every roster and completes the run" do
    put_on_waivers(players(:free_wr))
    client = claiming_client
    run = new_run

    PredictWaiverClaimsJob.new.perform(run, client: client)

    assert run.reload.completed?
    assert_equal 2, run.teams_predicted
    assert_equal 2, run.claims_count
    assert_equal 0, run.teams_failed
    assert_equal 2, client.prompts.size
    assert_not_nil run.finished_at
  end

  test "bills every call, including teams predicted to sit the week out" do
    put_on_waivers(players(:free_wr))
    run = new_run

    PredictWaiverClaimsJob.new.perform(run, client: StubLlmClient.new("[]"))

    assert_equal 0, run.reload.claims_count
    assert_in_delta 0.02, run.cost_usd.to_f, 0.0001
  end

  test "records what the run consumed" do
    put_on_waivers(players(:free_wr))
    run = new_run

    PredictWaiverClaimsJob.new.perform(run, client: claiming_client)

    # Two rosters, 1000 + 100 tokens each.
    assert_equal 2_000, run.reload.prompt_tokens
    assert_equal 200, run.output_tokens
    assert_equal 2_200, run.total_tokens
  end

  test "an unpriced model leaves cost unknown rather than reporting zero" do
    put_on_waivers(players(:free_wr))
    client = StubLlmClient.new("[]")
    client.define_singleton_method(:complete) do |prompt:, system: nil, schema: nil|
      Gemini::Response.new(text: "[]", model: "gemini-3.5-flash-lite", cost_usd: nil)
    end
    run = new_run

    PredictWaiverClaimsJob.new.perform(run, client: client)

    assert run.reload.completed?
    assert_nil run.cost_usd, "unknown cost must not be recorded as free"
  end

  test "completes without calling the model when nobody is on waivers" do
    client = StubLlmClient.new("[]")
    run = new_run

    PredictWaiverClaimsJob.new.perform(run, client: client)

    assert run.reload.completed?
    assert_empty client.prompts
  end

  test "one failed team does not lose the others and is counted" do
    put_on_waivers(players(:free_wr))
    calls = 0
    client = StubLlmClient.new(lambda { |_prompt|
      calls += 1
      raise Claude::InvocationError, "boom" if calls == 1

      JSON.generate([ { "add_player_id" => "5849", "amount" => 5, "priority" => 1 } ])
    })
    run = new_run

    PredictWaiverClaimsJob.new.perform(run, client: client)

    assert run.reload.completed?
    assert_equal 1, run.teams_predicted
    assert_equal 1, run.teams_failed
    assert_equal 1, run.claims_count
  end

  test "a run where every team failed is failed, not completed" do
    put_on_waivers(players(:free_wr))
    client = StubLlmClient.new(->(_) { raise Gemini::ConfigurationError, "No gemini.api_key" })
    run = new_run

    PredictWaiverClaimsJob.new.perform(run, client: client)

    assert run.reload.failed?, "a run that predicted nothing should not report success"
    assert_equal 0, run.teams_predicted
    assert_equal 2, run.teams_failed
    assert_equal 2, run.teams_total
  end

  test "the run records why the teams failed" do
    put_on_waivers(players(:free_wr))
    client = StubLlmClient.new(->(_) { raise Gemini::ConfigurationError, "No gemini.api_key" })

    run = new_run
    PredictWaiverClaimsJob.new.perform(run, client: client)

    assert_match "No gemini.api_key", run.reload.error
    assert_match "ConfigurationError", run.error
  end

  test "the most common failure is the one reported" do
    put_on_waivers(players(:free_wr))
    # A third roster, so one failure mode can actually outnumber another.
    Roster.create!(league: @league, sleeper_roster_id: 3)
    calls = 0
    client = StubLlmClient.new(lambda { |_|
      calls += 1
      raise(Gemini::ConfigurationError, "no key") if calls > 1

      raise Waivers::PredictionError, "one-off parse problem"
    })

    run = new_run
    PredictWaiverClaimsJob.new.perform(run, client: client)

    assert_match "no key", run.reload.error
  end

  test "a partly failed run still completes" do
    put_on_waivers(players(:free_wr))
    calls = 0
    client = StubLlmClient.new(lambda { |_|
      calls += 1
      raise(Gemini::ConfigurationError, "no key") if calls == 1

      JSON.generate([ { "add_player_id" => "5849", "amount" => 5, "priority" => 1 } ])
    })

    run = new_run
    PredictWaiverClaimsJob.new.perform(run, client: client)

    assert run.reload.completed?
    assert_equal 1, run.teams_failed
    assert_match "no key", run.error
  end

  test "an unexpected failure marks the run failed and re-raises" do
    put_on_waivers(players(:free_wr))
    client = StubLlmClient.new(->(_) { raise ArgumentError, "kaboom" })
    run = new_run

    assert_raises(ArgumentError) { PredictWaiverClaimsJob.new.perform(run, client: client) }

    assert run.reload.failed?
    assert_match "kaboom", run.error
  end

  test "start_for opens a run and enqueues it" do
    run, started = nil
    assert_enqueued_with(job: PredictWaiverClaimsJob) do
      run, started = PredictWaiverClaimsJob.start_for(@league, week: 1)
    end

    assert started
    assert run.running?
  end

  test "start_for refuses to open a second run for a week already going" do
    first, = PredictWaiverClaimsJob.start_for(@league, week: 1)

    assert_no_difference -> { WaiverPredictionRun.count } do
      second, started = PredictWaiverClaimsJob.start_for(@league, week: 1)

      assert_not started
      assert_equal first, second
    end
  end

  test "a finished run does not block the next one" do
    first, = PredictWaiverClaimsJob.start_for(@league, week: 1)
    first.complete!

    _, started = PredictWaiverClaimsJob.start_for(@league, week: 1)

    assert started
  end

  test "an abandoned run stops blocking once it goes stale" do
    stuck = new_run
    stuck.update!(started_at: (WaiverPredictionRun::STALE_AFTER + 1.minute).ago)

    _, started = PredictWaiverClaimsJob.start_for(@league, week: 1)

    assert started
    assert stuck.reload.stale?
  end

  test "a different week runs alongside" do
    PredictWaiverClaimsJob.start_for(@league, week: 1)

    _, started = PredictWaiverClaimsJob.start_for(@league, week: 2)

    assert started
  end
end

require "test_helper"

# Covers opening a run and queueing its teams. The work itself is
# PredictTeamWaiverClaimsJob's.
class PredictWaiverClaimsJobTest < ActiveJob::TestCase
  setup do
    @league = leagues(:faab)
    @league.update!(roster_positions: %w[QB RB WR FLEX BN BN], settings: { "type" => 3 })
    LeagueProjection.create!(league: @league, player: players(:free_wr), season: @league.season,
                             week: 1, next_week_points: 14.0, computed_at: Time.current)
  end

  def put_on_waivers(player = players(:free_wr))
    LeaguePlayer.create!(league: @league, player: player,
                         waiver_clears_at: 2.days.from_now, settings: {})
  end

  test "opens a run and queues one job per team" do
    put_on_waivers

    run = nil
    assert_enqueued_jobs 2, only: PredictTeamWaiverClaimsJob do
      run, = PredictWaiverClaimsJob.start_for(@league, week: 1)
    end

    assert run.running?
    assert_equal @league.rosters.count, run.waiver_prediction_teams.count
    assert run.waiver_prediction_teams.all?(&:pending?)
  end

  test "queues nothing and closes the run when nobody is on waivers" do
    run = nil
    assert_no_enqueued_jobs only: PredictTeamWaiverClaimsJob do
      run, = PredictWaiverClaimsJob.start_for(@league, week: 1)
    end

    assert run.reload.completed?
    assert_equal 0, run.claims_count
  end

  test "refuses to open a second run for a week already going" do
    put_on_waivers
    first, = PredictWaiverClaimsJob.start_for(@league, week: 1)

    assert_no_difference -> { WaiverPredictionRun.count } do
      second, started = PredictWaiverClaimsJob.start_for(@league, week: 1)

      assert_not started
      assert_equal first, second
    end
  end

  test "a finished run does not block the next one" do
    put_on_waivers
    first, = PredictWaiverClaimsJob.start_for(@league, week: 1)
    first.complete!

    _, started = PredictWaiverClaimsJob.start_for(@league, week: 1)

    assert started
  end

  test "an abandoned run stops blocking once it goes stale" do
    put_on_waivers
    stuck, = PredictWaiverClaimsJob.start_for(@league, week: 1)
    stuck.update!(started_at: (WaiverPredictionRun::STALE_AFTER + 1.minute).ago)

    _, started = PredictWaiverClaimsJob.start_for(@league, week: 2)

    assert started
    assert stuck.reload.stale?
  end

  test "a different week runs alongside" do
    put_on_waivers
    PredictWaiverClaimsJob.start_for(@league, week: 1)

    _, started = PredictWaiverClaimsJob.start_for(@league, week: 2)

    assert started
  end
end

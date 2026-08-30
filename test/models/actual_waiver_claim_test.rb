require "test_helper"

class ActualWaiverClaimTest < ActiveSupport::TestCase
  setup do
    @league = leagues(:faab)
    @roster = rosters(:ben)
  end

  def prediction(amount:, add: players(:free_wr), drop: players(:rostered_rb), week: 1,
                 status: "completed", started_at: Time.current)
    run = WaiverPredictionRun.create!(league: @league, week: week, status: status,
                                      started_at: started_at, finished_at: Time.current)
    WaiverClaim.create!(league: @league, roster: @roster, waiver_prediction_run: run,
                        add_player: add, drop_player: drop, week: week, amount: amount,
                        priority: 1, generated_at: Time.current)
  end

  def actual(amount:, add: players(:free_wr), drop: players(:rostered_rb), week: 1,
             status: "complete", id: SecureRandom.hex(4))
    ActualWaiverClaim.create!(league: @league, roster: @roster, add_player: add,
                              drop_player: drop, week: week, amount: amount,
                              status: status, sleeper_transaction_id: id)
  end

  test "a matching player and drop is an exact hit" do
    predicted = prediction(amount: 100)

    claim = actual(amount: 100)

    assert_equal predicted, claim.waiver_claim
    assert_equal ActualWaiverClaim::EXACT, claim.outcome
    assert_equal 0.0, claim.outcome_ratio.to_f
  end

  test "the right player with a different drop is partial" do
    prediction(amount: 100, drop: players(:rostered_rb))
    other = Player.create!(sleeper_player_id: "9100", full_name: "Someone Else",
                           position: "WR", active: true)

    claim = actual(amount: 100, drop: other)

    assert_equal ActualWaiverClaim::PARTIAL, claim.outcome
  end

  test "predicting no drop while they dropped someone is partial" do
    prediction(amount: 50, drop: nil)

    assert_equal ActualWaiverClaim::PARTIAL, actual(amount: 50).outcome
  end

  test "outcome_ratio is the signed share by which the real bid beat ours" do
    prediction(amount: 100)

    # The worked example: predicted $100, actual $110 => 0.1
    assert_in_delta 0.1, actual(amount: 110).outcome_ratio.to_f, 0.0001
  end

  test "a bid below the prediction gives a negative ratio" do
    prediction(amount: 100)

    assert_in_delta(-0.1, actual(amount: 90).outcome_ratio.to_f, 0.0001)
  end

  test "a zero-dollar prediction has no proportional error" do
    prediction(amount: 0)

    claim = actual(amount: 5)

    assert_equal ActualWaiverClaim::EXACT, claim.outcome
    assert_nil claim.outcome_ratio
  end

  test "a claim on a player we did not predict counts as a miss" do
    prediction(amount: 100, add: players(:rostered_rb))

    claim = actual(amount: 40, add: players(:free_wr))

    assert_nil claim.waiver_claim
    assert_equal ActualWaiverClaim::UNPREDICTED, claim.outcome
  end

  test "a week we never predicted leaves outcome unset rather than blaming the model" do
    claim = actual(amount: 40)

    assert_nil claim.waiver_claim
    assert_nil claim.outcome
  end

  test "predictions from another week do not match" do
    prediction(amount: 100, week: 2)

    assert_nil actual(amount: 100, week: 1).waiver_claim
  end

  test "predictions for another roster do not match" do
    prediction(amount: 100)
    claim = ActualWaiverClaim.create!(league: @league, roster: rosters(:rival),
                                      add_player: players(:free_wr), week: 1, amount: 100,
                                      status: "complete", sleeper_transaction_id: "x1")

    assert_nil claim.waiver_claim
  end

  test "the newest finished run wins when several predicted the same claim" do
    prediction(amount: 50, started_at: 2.hours.ago)
    newest = prediction(amount: 80, started_at: 1.minute.ago)

    assert_equal newest, actual(amount: 80).waiver_claim
  end

  test "a run still in flight is not matched against" do
    prediction(amount: 100, status: "running")

    claim = actual(amount: 100)

    assert_nil claim.waiver_claim
    assert_nil claim.outcome
  end

  test "won and lost claims both link to predictions" do
    prediction(amount: 100)

    assert_equal ActualWaiverClaim::EXACT, actual(amount: 100, status: "failed").outcome
  end
end

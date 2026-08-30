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

  test "predicts for every roster in the league" do
    put_on_waivers(players(:free_wr))
    client = StubClaudeClient.new(JSON.generate([
      { "add_player_id" => "5849", "amount" => 5, "priority" => 1 }
    ]))

    count = PredictWaiverClaimsJob.new.perform(@league, week: 1, client: client)

    assert_equal 2, count
    assert_equal 2, client.prompts.size
    assert_equal @league.rosters.count, WaiverClaim.where(league: @league).count
  end

  test "does nothing when nobody is on waivers" do
    client = StubClaudeClient.new("[]")

    assert_equal 0, PredictWaiverClaimsJob.new.perform(@league, week: 1, client: client)
    assert_empty client.prompts
  end

  test "one failed team does not lose the others" do
    put_on_waivers(players(:free_wr))
    calls = 0
    client = StubClaudeClient.new(lambda { |_prompt|
      calls += 1
      raise Claude::InvocationError, "boom" if calls == 1

      JSON.generate([ { "add_player_id" => "5849", "amount" => 5, "priority" => 1 } ])
    })

    count = PredictWaiverClaimsJob.new.perform(@league, week: 1, client: client)

    assert_equal 1, count
  end
end

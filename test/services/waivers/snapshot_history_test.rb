require "test_helper"

module Waivers
  # Covers the bid history fed back into a team's context.
  class SnapshotHistoryTest < ActiveSupport::TestCase
    setup do
      @league = leagues(:faab)
      @league.update!(roster_positions: %w[QB RB WR FLEX BN BN], settings: { "type" => 3 })
      LeaguePlayer.create!(league: @league, player: players(:free_wr),
                           waiver_clears_at: 2.days.from_now, settings: {})
      LeagueProjection.create!(league: @league, player: players(:free_wr), season: @league.season,
                               week: 3, next_week_points: 14.0, computed_at: Time.current)
    end

    def actual(week:, amount:, roster: rosters(:ben), status: "complete",
               player: players(:free_wr), predicted: nil)
      if predicted
        run = WaiverPredictionRun.create!(league: @league, week: week, status: "completed",
                                          started_at: Time.current, finished_at: Time.current)
        WaiverClaim.create!(league: @league, roster: roster, waiver_prediction_run: run,
                            add_player: player, week: week, amount: predicted, priority: 1,
                            generated_at: Time.current)
      end

      ActualWaiverClaim.create!(league: @league, roster: roster, add_player: player,
                                week: week, amount: amount, status: status,
                                sleeper_transaction_id: SecureRandom.hex(5))
    end

    def context(week: 3, roster: rosters(:ben))
      Snapshot.new(@league, week: week).context_for(roster)
    end

    test "league context carries what claims have really cost" do
      actual(week: 1, amount: 45)
      actual(week: 2, amount: 12, status: "failed")

      bids = context.dig(:league, :recent_bids)

      assert_equal 2, bids.size
      assert_equal [ "lost", "won" ], bids.map { |b| b[:result] }.sort
      assert_includes bids.map { |b| b[:amount] }, 45
    end

    test "the week being predicted is excluded, so the answer is not leaked" do
      actual(week: 3, amount: 99)

      assert_empty context(week: 3).dig(:league, :recent_bids)
    end

    test "team history summarises the manager's own record" do
      actual(week: 1, amount: 45)
      actual(week: 2, amount: 15, status: "failed")

      history = context.dig(:team, :bidding_history)

      assert_equal 2, history[:claims_made]
      assert_equal 1, history[:claims_won]
      assert_equal 45, history[:total_spent]
      assert_equal 45, history[:largest_bid]
      assert_equal 30.0, history[:median_bid]
    end

    test "history reports how our past predictions scored for this manager" do
      actual(week: 1, amount: 110, predicted: 100)

      history = context.dig(:team, :bidding_history)
      claim = history[:claims].sole

      assert_equal 100, claim[:we_predicted]
      assert_in_delta 0.1, claim[:our_error], 0.0001
      assert_equal "exact", claim[:match]
      assert_in_delta 0.1, history[:median_prediction_deviation], 0.0001
    end

    test "a team with no history says so rather than showing empty stats" do
      history = context.dig(:team, :bidding_history)

      assert_equal 0, history[:claims_made]
      assert_match "No waiver claims", history[:note]
    end

    test "another team's claims do not appear in this team's history" do
      actual(week: 1, amount: 45, roster: rosters(:rival))

      assert_equal 0, context(roster: rosters(:ben)).dig(:team, :bidding_history, :claims_made)
      # But they are still visible league-wide as a price anchor.
      assert_equal 1, context(roster: rosters(:ben)).dig(:league, :recent_bids).size
    end

    test "rivals carry their spending record so contention can be judged" do
      actual(week: 1, amount: 80, roster: rosters(:rival))

      rival = context(roster: rosters(:ben))[:rivals].sole

      assert_equal 1, rival[:claims_made]
      assert_equal 80, rival[:largest_bid_so_far]
    end

    test "history is capped so the situation does not drown in it" do
      15.times { |i| actual(week: 1, amount: i + 1) }

      assert_operator context.dig(:team, :bidding_history, :claims).size,
                      :<=, Snapshot::TEAM_BID_HISTORY
    end

    test "the prompt tells the model to anchor on real prices" do
      actual(week: 1, amount: 45, predicted: 30)
      prompt = Prompt.new(context: context, league: @league).user

      assert_includes prompt, "recent_bids"
      assert_includes prompt, "bidding_history"
      assert_includes prompt, "The winning bids set the going rate"
      assert_includes prompt, "we_predicted"
    end
  end
end

require "test_helper"

module SleeperSync
  class WaiverTransactionSyncTest < ActiveSupport::TestCase
    setup do
      @league = leagues(:faab)
      @client = StubSleeperClient.new
    end

    # Shaped like a real Sleeper waiver transaction.
    def waiver(id:, add:, drop: nil, bid: 25, status: "complete", roster: 1, seq: 1)
      { "type" => "waiver", "status" => status, "transaction_id" => id,
        "settings" => { "waiver_bid" => bid, "seq" => seq },
        "adds" => { add => roster }, "drops" => (drop ? { drop => roster } : {}),
        "roster_ids" => [ roster ], "created" => 1_759_374_338_427,
        "status_updated" => 1_759_388_681_440 }
    end

    def sync(transactions, week: 1)
      @client.define_singleton_method(:league_transactions) { |_id, _round| transactions }
      WaiverTransactionSync.new(client: @client).call(@league, week)
    end

    test "stores a winning claim with its bid" do
      count = sync([ waiver(id: "t1", add: "5849", drop: "4034", bid: 45) ])

      assert_equal 1, count
      claim = ActualWaiverClaim.sole
      assert_equal players(:free_wr), claim.add_player
      assert_equal players(:rostered_rb), claim.drop_player
      assert_equal 45, claim.amount
      assert_equal rosters(:ben), claim.roster
      assert claim.won?
      assert_equal 1, claim.sequence
      assert_not_nil claim.processed_at
    end

    test "keeps losing claims, which are the counterfactual" do
      sync([ waiver(id: "t1", add: "5849", bid: 60, status: "failed") ])

      claim = ActualWaiverClaim.sole
      assert claim.lost?
      assert_equal 60, claim.amount
    end

    test "ignores free agent pickups, which cost nothing" do
      free_agent = { "type" => "free_agent", "status" => "complete", "transaction_id" => "f1",
                     "adds" => { "5849" => 1 }, "drops" => {}, "settings" => nil }

      assert_equal 0, sync([ free_agent ])
      assert_empty ActualWaiverClaim.all
    end

    test "a zero-dollar claim is still a claim" do
      sync([ waiver(id: "t1", add: "5849", bid: 0) ])

      assert_equal 0, ActualWaiverClaim.sole.amount
    end

    test "a claim with no drop is stored without one" do
      sync([ waiver(id: "t1", add: "5849") ])

      assert_nil ActualWaiverClaim.sole.drop_player
    end

    test "skips players and rosters we do not know" do
      assert_equal 0, sync([ waiver(id: "t1", add: "no-such-player") ])
      assert_equal 0, sync([ waiver(id: "t2", add: "5849", roster: 99) ])
    end

    test "re-syncing updates in place rather than duplicating" do
      sync([ waiver(id: "t1", add: "5849", bid: 20, status: "failed") ])

      assert_no_difference -> { ActualWaiverClaim.count } do
        sync([ waiver(id: "t1", add: "5849", bid: 20, status: "complete") ])
      end

      assert ActualWaiverClaim.sole.won?
    end

    test "backfill walks every week up to the given one" do
      weeks = []
      @client.define_singleton_method(:league_transactions) do |_id, round|
        weeks << round
        []
      end

      WaiverTransactionSync.new(client: @client).backfill(@league, through_week: 4)

      assert_equal [ 1, 2, 3, 4 ], weeks
    end

    test "each add in one transaction becomes its own claim" do
      combined = waiver(id: "t1", add: "5849")
      combined["adds"]["4034"] = 1

      assert_equal 2, sync([ combined ])
    end
  end
end

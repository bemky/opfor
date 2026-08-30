require "test_helper"

module SleeperSync
  class OwnershipSyncTest < ActiveSupport::TestCase
    setup do
      @client = StubResearchClient.new(
        "4034" => { "owned" => 99.6, "started" => 99.2 },
        "5849" => { "owned" => 41.3, "started" => 12.8 },
        "not-a-player-we-store" => { "owned" => 3.0, "started" => 1.0 }
      )
    end

    test "stores roster and start percentages for known players" do
      written = OwnershipSync.new(client: @client).call(season: "2026", week: 1)

      assert_equal 2, written
      row = PlayerOwnership.find_by(player: players(:free_wr))
      assert_equal 41.3, row.owned.to_f
      assert_equal 12.8, row.started.to_f
      assert_equal 1, row.week
      assert_not_nil row.captured_at
    end

    test "stashed is the share rostering but not starting" do
      OwnershipSync.new(client: @client).call(season: "2026", week: 1)

      assert_in_delta 28.5, PlayerOwnership.find_by(player: players(:free_wr)).stashed.to_f, 0.01
    end

    test "skips players we do not store" do
      assert_no_difference -> { Player.count } do
        OwnershipSync.new(client: @client).call(season: "2026", week: 1)
      end
    end

    test "an empty payload writes nothing" do
      assert_equal 0, OwnershipSync.new(client: StubResearchClient.new).call(season: "2026", week: 1)
    end

    test "the league type is passed through and recorded" do
      OwnershipSync.new(client: @client).call(season: "2026", week: 1, league_type: 2)

      assert_equal [ 2 ], @client.league_types_requested
      assert_equal 2, PlayerOwnership.first.league_type
    end

    test "cohorts are stored side by side rather than overwriting" do
      @client.payloads[2] = { "5849" => { "owned" => 88.0, "started" => 50.0 } }

      OwnershipSync.new(client: @client).call(season: "2026", week: 1, league_type: 0)
      OwnershipSync.new(client: @client).call(season: "2026", week: 1, league_type: 2)

      rows = PlayerOwnership.where(player: players(:free_wr)).order(:league_type)
      assert_equal [ 41.3, 88.0 ], rows.map { |row| row.owned.to_f }
    end

    test "re-running overwrites the week in place with fresher numbers" do
      OwnershipSync.new(client: @client).call(season: "2026", week: 1)
      @client.payloads[[ 0, 1 ]] = { "5849" => { "owned" => 55.5, "started" => 20.0 } }

      assert_no_difference -> { PlayerOwnership.count } do
        OwnershipSync.new(client: @client).call(season: "2026", week: 1)
      end

      assert_equal 55.5, PlayerOwnership.find_by(player: players(:free_wr)).owned.to_f
    end

    test "weeks are kept as a series" do
      OwnershipSync.new(client: @client).call(season: "2026", week: 1)
      OwnershipSync.new(client: @client).call(season: "2026", week: 2)

      assert_equal [ 1, 2 ], PlayerOwnership.where(player: players(:free_wr)).order(:week).map(&:week)
      assert_equal 2, PlayerOwnership.latest_week(season: "2026")
    end

    test "latest_week is scoped to the cohort" do
      OwnershipSync.new(client: @client).call(season: "2026", week: 5, league_type: 0)

      assert_equal 5, PlayerOwnership.latest_week(season: "2026", league_type: 0)
      assert_nil PlayerOwnership.latest_week(season: "2026", league_type: 2)
    end

    test "backfill walks every week of a completed season" do
      OwnershipSync.new(client: @client).backfill(season: "2025", weeks: 1..3)

      assert_equal [ 1, 2, 3 ], @client.calls.map { |call| call[1] }
      assert_equal 6, PlayerOwnership.where(season: "2025").count
    end
  end
end

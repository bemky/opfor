require "test_helper"

module Waivers
  class LineupTest < ActiveSupport::TestCase
    Fake = Struct.new(:id, :position, :points) do
      def next_week_points = points
    end

    def player(id, position, points) = Fake.new(id, position, points)

    test "fills dedicated slots with the best player at each position" do
      players = [ player(1, "QB", 20), player(2, "QB", 10), player(3, "RB", 15) ]

      result = Lineup.optimal(players, %w[QB RB BN])

      assert_equal [ 1, 3 ], result.starter_ids
      assert_equal 35.0, result.points
      assert_equal [ 2 ], result.bench.map(&:id)
    end

    test "flex takes the best of whatever is left" do
      players = [ player(1, "RB", 20), player(2, "RB", 18), player(3, "WR", 19) ]

      result = Lineup.optimal(players, %w[RB FLEX])

      # RB slot takes the best RB, flex then prefers the WR over the second RB.
      assert_equal [ 1, 3 ], result.starter_ids
      assert_equal 39.0, result.points
    end

    test "a flex will not take an ineligible position" do
      players = [ player(1, "QB", 30), player(2, "WR", 5) ]

      result = Lineup.optimal(players, %w[FLEX])

      assert_equal [ 2 ], result.starter_ids
    end

    test "super flex admits a quarterback" do
      players = [ player(1, "QB", 30), player(2, "WR", 5) ]

      result = Lineup.optimal(players, %w[SUPER_FLEX])

      assert_equal [ 1 ], result.starter_ids
    end

    test "an unfillable slot scores zero rather than blowing up" do
      result = Lineup.optimal([ player(1, "QB", 30) ], %w[QB RB])

      assert_equal 30.0, result.points
      assert_nil result.starters.last.player
    end

    test "bench and IR slots are not started" do
      players = [ player(1, "QB", 30), player(2, "QB", 20) ]

      result = Lineup.optimal(players, %w[QB BN IR])

      assert_equal 1, result.starters.size
      assert_equal [ 2 ], result.bench.map(&:id)
    end
  end
end

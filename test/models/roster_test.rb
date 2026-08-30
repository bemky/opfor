require "test_helper"

class RosterTest < ActiveSupport::TestCase
  test "faab_remaining subtracts spend from the league budget" do
    assert_equal 65, rosters(:ben).faab_remaining
    assert_equal 100, rosters(:rival).faab_remaining
  end

  test "faab_remaining is nil when the league has no budget" do
    roster = rosters(:ben)
    roster.league.update!(waiver_budget: nil)

    assert_nil roster.reload.faab_remaining
  end

  test "name falls back to the roster id without a team" do
    roster = rosters(:ben)
    roster.update!(team: nil)

    assert_equal "Roster 1", roster.name
  end

  test "name prefers the team name" do
    assert_equal "Opfor", rosters(:ben).name
  end

  test "record renders ties only when there are some" do
    assert_equal "3-1", rosters(:ben).record

    rosters(:ben).update!(ties: 1)
    assert_equal "3-1-1", rosters(:ben).record
  end
end

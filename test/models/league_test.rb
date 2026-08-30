require "test_helper"

class LeagueTest < ActiveSupport::TestCase
  test "faab? is true only for waiver_type 2" do
    assert leagues(:faab).faab?
    assert_not leagues(:rolling).faab?
  end

  test "free_agents excludes players rostered anywhere in the league" do
    free_agents = leagues(:faab).free_agents

    assert_includes free_agents, players(:free_wr)
    assert_not_includes free_agents, players(:rostered_rb)
  end

  test "free_agents excludes inactive players" do
    assert_not_includes leagues(:faab).free_agents, players(:retired_te)
  end

  test "a player rostered in another league is still a free agent here" do
    other = leagues(:rolling)

    assert_includes other.free_agents, players(:rostered_rb)
  end

  test "eligible_positions expands flex slots and drops bench slots" do
    leagues(:faab).update!(roster_positions: %w[QB RB RB WR WR FLEX BN BN IR])

    assert_equal %w[QB RB WR TE], leagues(:faab).eligible_positions
  end

  test "eligible_positions excludes positions the league never starts" do
    leagues(:faab).update!(roster_positions: %w[QB RB WR WR FLEX FLEX BN])

    assert_not_includes leagues(:faab).eligible_positions, "K"
    assert_not_includes leagues(:faab).eligible_positions, "DEF"
  end

  test "eligible_positions keeps kickers and defenses when the league starts them" do
    leagues(:faab).update!(roster_positions: %w[QB RB WR TE K DEF BN])

    assert_equal %w[QB RB WR TE K DEF], leagues(:faab).eligible_positions
  end

  test "super flex admits quarterbacks" do
    leagues(:faab).update!(roster_positions: %w[QB SUPER_FLEX BN])

    assert_equal %w[QB RB WR TE], leagues(:faab).eligible_positions
  end

  test "eligible_positions falls back to the standard set when unknown" do
    leagues(:faab).update!(roster_positions: [])

    assert_equal Player::FANTASY_POSITIONS, leagues(:faab).eligible_positions
  end

  test "to_param is the sleeper league id" do
    assert_equal "1000000000000000001", leagues(:faab).to_param
  end
end

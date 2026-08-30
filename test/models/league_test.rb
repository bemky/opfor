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

  test "to_param is the sleeper league id" do
    assert_equal "1000000000000000001", leagues(:faab).to_param
  end
end

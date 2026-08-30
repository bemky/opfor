require "test_helper"

class PlayerTest < ActiveSupport::TestCase
  test "by_search_rank sorts unranked players last" do
    players(:free_wr).update!(search_rank: nil)

    ranked = Player.by_search_rank.to_a

    assert_equal players(:rostered_rb), ranked.first
    assert_equal players(:free_wr), ranked.last
  end

  test "trending_adds reads the cached trend snapshot" do
    assert_equal 4821, players(:free_wr).trending_adds
    assert_nil players(:rostered_rb).trending_adds
  end

  test "name falls back to first and last name" do
    player = players(:free_wr)
    player.update!(full_name: nil)

    assert_equal "Free Receiver", player.name
  end
end

require "test_helper"

class PlayerProjectionTest < ActiveSupport::TestCase
  # +game_id+ is what tells a bye apart from a player Sleeper simply has no
  # numbers for, so the fixtures here mirror both shapes.
  def projection(player, week, game_id:, stats: { "pts_ppr" => 10.0 })
    PlayerProjection.create!(player: player, season: "2025", week: week,
                             stats: stats, game_id: game_id)
  end

  test "a team whose rows all lack a game id that week is on bye" do
    projection(players(:rostered_rb), 1, game_id: "2025101")
    projection(players(:rostered_rb), 2, game_id: nil)
    projection(players(:free_wr), 1, game_id: "2025102")
    projection(players(:free_wr), 2, game_id: "2025108")

    assert_equal({ "KC" => 2 }, PlayerProjection.bye_weeks(season: "2025"))
  end

  test "an empty stat line still proves the team played" do
    projection(players(:rostered_rb), 1, game_id: "2025101")
    # Sleeper returns a row for every player it knows, most of them empty --
    # but the game id is on all of them, not just the ones it projects.
    projection(players(:rostered_rb), 2, game_id: "2025109", stats: { "adp_dd_ppr" => 1000.0 })

    assert_empty PlayerProjection.bye_weeks(season: "2025")
  end

  test "a stray row from a player who has since joined the team does not hide a bye" do
    players(:retired_te).update!(nfl_team: "KC")
    # Signed by KC after week 2, so his week-2 row is his old team's game.
    late_arrival = Player.create!(sleeper_player_id: "9001", full_name: "Late Arrival",
                                 position: "WR", nfl_team: "KC")

    [ players(:rostered_rb), players(:retired_te), late_arrival ].each do |player|
      projection(player, 1, game_id: "2025101")
    end
    projection(players(:rostered_rb), 2, game_id: nil)
    projection(players(:retired_te), 2, game_id: nil)
    projection(late_arrival, 2, game_id: "2025112")

    assert_equal({ "KC" => 2 }, PlayerProjection.bye_weeks(season: "2025"))
  end

  test "a team we have no rows for at all is missing, not on bye" do
    projection(players(:rostered_rb), 1, game_id: "2025101")

    byes = PlayerProjection.bye_weeks(season: "2025")

    assert_not byes.key?("BUF")
    assert_empty byes
  end

  test "the season row is ignored" do
    projection(players(:rostered_rb), PlayerProjection::SEASON_ROW_WEEK, game_id: nil)
    projection(players(:rostered_rb), 1, game_id: "2025101")

    assert_empty PlayerProjection.bye_weeks(season: "2025")
  end

  test "byes from another season do not leak in" do
    projection(players(:rostered_rb), 1, game_id: "2025101")
    PlayerProjection.create!(player: players(:rostered_rb), season: "2024", week: 2,
                             stats: {}, game_id: nil)

    assert_empty PlayerProjection.bye_weeks(season: "2025")
  end
end

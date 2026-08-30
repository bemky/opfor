require "test_helper"

module Waivers
  # Covers the NFL bye schedule carried into a team's context: what a roster
  # loses in the weeks ahead, and which candidates are off when.
  class SnapshotByesTest < ActiveSupport::TestCase
    setup do
      @league = leagues(:faab)
      @league.update!(roster_positions: %w[QB RB WR FLEX BN BN], settings: { "type" => 3 })

      # free_wr (BUF) is the only thing on waivers.
      LeaguePlayer.create!(league: @league, player: players(:free_wr),
                           waiver_clears_at: 2.days.from_now, settings: {})
      project(players(:free_wr), 11.0)
      project(players(:rostered_rb), 14.0)

      # KC is off in week 5, BUF in week 7.
      schedule(players(:rostered_rb), plays: [ 3, 4, 6 ], off: 5)
      schedule(players(:free_wr), plays: [ 3, 4, 5, 6 ], off: 7)
    end

    def project(player, points)
      LeagueProjection.create!(league: @league, player: player, season: @league.season,
                               week: 3, next_week_points: points, computed_at: Time.current)
    end

    def schedule(player, plays:, off:)
      plays.each do |week|
        PlayerProjection.create!(player: player, season: @league.season, week: week,
                                 stats: { "pts_ppr" => 10.0 }, game_id: "2025#{week}")
      end
      PlayerProjection.create!(player: player, season: @league.season, week: off,
                               stats: { "pts_ppr" => 0.0 }, game_id: nil)
    end

    def context(week: 3, roster: rosters(:ben))
      Snapshot.new(@league, week: week).context_for(roster)
    end

    test "a team sees the weeks ahead where it loses players" do
      bye = context.dig(:team, :upcoming_byes).sole

      assert_equal 5, bye[:week]
      assert_equal 2, bye[:weeks_away]
      assert_equal 1, bye[:starters_out]
      assert_in_delta 14.0, bye[:starter_points_out], 0.001
      assert_equal "Rostered Back", bye[:players].sole[:name]
      assert bye[:players].sole[:starter]
    end

    test "byes already behind the week being predicted are not listed" do
      assert_empty context(week: 6).dig(:team, :upcoming_byes)
    end

    test "the bye a team is in right now still counts as upcoming" do
      assert_equal 0, context(week: 5).dig(:team, :upcoming_byes).sole[:weeks_away]
    end

    test "a bench player's bye is listed but does not count as a starter out" do
      # A kicker in a league with no K slot never starts.
      players(:retired_te).update!(nfl_team: "KC", position: "K")
      RosterPlayer.create!(roster: rosters(:ben), player: players(:retired_te), starter: false)

      bye = context.dig(:team, :upcoming_byes).sole

      assert_equal 2, bye[:players].size
      assert_equal 1, bye[:starters_out]
      assert_in_delta 14.0, bye[:starter_points_out], 0.001
    end

    test "roster players carry their own bye week" do
      starter = context.dig(:team, :starters).find { |slot| slot[:name] == "Rostered Back" }

      assert_equal 5, starter[:bye_week]
    end

    test "waiver candidates carry the week they are off" do
      candidate = context[:waiver_candidates]["WR"].sole

      assert_equal "Free Receiver", candidate[:name]
      assert_equal 7, candidate[:bye_week]
    end

    test "rivals show how many starters they are about to lose" do
      RosterPlayer.create!(roster: rosters(:rival), player: players(:rostered_rb), starter: true)

      rival = context(roster: rosters(:ben))[:rivals].sole

      assert_equal({ "5" => 1 }, rival[:starters_on_bye])
    end

    test "a player whose team we have no schedule for reports no bye" do
      players(:retired_te).update!(nfl_team: "SEA", position: "K")
      RosterPlayer.create!(roster: rosters(:ben), player: players(:retired_te), starter: false)

      bench = context.dig(:team, :bench).sole

      assert_equal "Retired End", bench[:name]
      assert_nil bench[:bye_week]
      assert_equal [ 5 ], context.dig(:team, :upcoming_byes).map { |bye| bye[:week] }
    end

    test "the prompt tells the model what to do with the bye schedule" do
      prompt = Prompt.new(context: context, league: @league).user

      assert_includes prompt, "upcoming_byes"
      assert_includes prompt, "bye_week"
      assert_includes prompt, "starters_on_bye"
    end
  end
end

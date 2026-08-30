module SleeperSync
  # Turns league-agnostic PlayerProjection rows into league-scored points.
  #
  # Cheap enough to run on every league sync: one pass over the projection
  # rows for the season, a dot product per row, then a single upsert.
  class LeagueProjectionBuilder
    BATCH_SIZE = 500

    # Sleeper only publishes weekly projections for players it considers
    # relevant that week, and coverage thins out the further ahead you look.
    # A player with no remaining weekly rows would otherwise rank at zero for
    # rest-of-season, so fall back to prorating their full-season row and flag
    # the row as an estimate.
    def call(league, week:, season: nil)
      season = (season || league.season).to_s
      scoring = league.scoring
      remaining = PlayerProjection.weeks_remaining(week)

      next_week = points_by_player(PlayerProjection.for_week(season, week), scoring)
      rest = summed_points_by_player(PlayerProjection.from_week(season, week), scoring)
      totals = points_by_player(PlayerProjection.for_season(season).season_totals, scoring)

      rows = build_rows(league, season, week, remaining, next_week, rest, totals)
      return 0 if rows.empty?

      rows.each_slice(BATCH_SIZE) do |batch|
        LeagueProjection.upsert_all(batch, unique_by: :index_league_projections_on_league_player_season,
                                    record_timestamps: true)
      end

      # A player who has dropped out of the projection set entirely should not
      # keep yesterday's numbers.
      league.league_projections.for_season(season)
            .where.not(player_id: rows.map { |row| row[:player_id] }).delete_all

      rows.size
    end

    private

    def build_rows(league, season, week, remaining, next_week, rest, totals)
      computed_at = Time.current
      player_ids = (next_week.keys | rest.keys | totals.keys)

      player_ids.map do |player_id|
        estimated = rest[player_id].nil? && totals[player_id].present?
        ros = if estimated
                totals[player_id] * remaining / PlayerProjection::REGULAR_SEASON_WEEKS.size.to_f
        else
                rest[player_id]
        end

        {
          league_id: league.id,
          player_id: player_id,
          season: season,
          week: week,
          next_week_points: next_week[player_id]&.round(2),
          rest_of_season_points: ros&.round(2),
          rest_of_season_estimated: estimated,
          computed_at: computed_at
        }
      end
    end

    def points_by_player(scope, scoring)
      scope.pluck(:player_id, :stats).each_with_object({}) do |(player_id, stats), points|
        points[player_id] = scoring.points_for(stats)
      end
    end

    def summed_points_by_player(scope, scoring)
      scope.pluck(:player_id, :stats).each_with_object({}) do |(player_id, stats), points|
        points[player_id] = (points[player_id] || 0.0) + scoring.points_for(stats)
      end
    end
  end
end

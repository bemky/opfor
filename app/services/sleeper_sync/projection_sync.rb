module SleeperSync
  # Pulls Sleeper's projections into PlayerProjection, league-agnostically.
  #
  # This is the expensive sync: one request per week at roughly 2MB each, so
  # it belongs in `rake sleeper:projections` or a nightly job, not in a web
  # request. Deriving a league's own numbers from what it stores is cheap --
  # see LeagueProjectionBuilder.
  class ProjectionSync
    BATCH_SIZE = 500

    attr_reader :client

    def initialize(client: SleeperSync.projections_client)
      @client = client
    end

    # Syncs weeks +from_week+..18 plus the full-season row. Returns the number
    # of projection rows written.
    def call(season:, from_week: 1, season_type: "regular")
      weeks = PlayerProjection::REGULAR_SEASON_WEEKS.select { |week| week >= from_week.to_i }
      written = 0

      weeks.each do |week|
        payload = client.week(season: season, week: week, season_type: season_type)
        written += store(payload, season: season, season_type: season_type, week: week)
      end

      payload = client.season(season: season, season_type: season_type)
      written += store(payload, season: season, season_type: season_type,
                       week: PlayerProjection::SEASON_ROW_WEEK)

      written
    end

    private

    def store(payload, season:, season_type:, week:)
      return 0 if payload.blank?

      player_ids = player_ids_by_sleeper_id
      rows = payload.filter_map { |entry| row_for(entry, player_ids, season, season_type, week) }
      return 0 if rows.empty?

      rows.each_slice(BATCH_SIZE) do |batch|
        PlayerProjection.upsert_all(batch, unique_by: :index_player_projections_on_player_and_week,
                                    record_timestamps: true)
      end

      rows.size
    end

    def row_for(entry, player_ids, season, season_type, week)
      stats = entry["stats"]
      # Sleeper returns a row for every player it knows at the position, most
      # of them with an empty stat line for future weeks. Those carry no
      # signal and would only bloat the table.
      return nil if stats.blank?

      player_id = player_ids[entry["player_id"].to_s]
      return nil if player_id.nil?

      {
        player_id: player_id,
        season: season.to_s,
        season_type: season_type,
        week: week,
        stats: stats,
        pts_ppr: stats["pts_ppr"],
        pts_half_ppr: stats["pts_half_ppr"],
        pts_std: stats["pts_std"],
        games: stats["gp"],
        # Kept for the bye schedule: set on every row for a team that plays,
        # null on all of them when it is off. `opponent` cannot stand in --
        # Sleeper fills that one in only for players it actually projects.
        game_id: entry["game_id"].presence,
        source_updated_at: epoch_ms(entry["last_modified"])
      }
    end

    def player_ids_by_sleeper_id
      @player_ids_by_sleeper_id ||= Player.pluck(:sleeper_player_id, :id).to_h
    end

    def epoch_ms(value)
      return nil if value.blank?

      Time.zone.at(value.to_i / 1000.0)
    end
  end
end

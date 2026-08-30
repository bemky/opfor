module SleeperSync
  # Snapshots Sleeper's roster% / start% into PlayerOwnership.
  #
  # Cheap -- one request, about 26KB -- so it runs on every league sync. For
  # the current season Sleeper serves a live snapshot rather than an archive,
  # so re-running overwrites the week in place with fresher numbers; the
  # weekly series only survives because we keep our own rows.
  class OwnershipSync
    BATCH_SIZE = 500

    attr_reader :client

    def initialize(client: SleeperSync.research_client)
      @client = client
    end

    def call(season:, week:, league_type: 0, season_type: "regular")
      payload = client.ownership(season: season, week: week,
                                 league_type: league_type, season_type: season_type)
      return 0 if payload.blank?

      rows = rows_for(payload, season, season_type, week, league_type)
      return 0 if rows.empty?

      rows.each_slice(BATCH_SIZE) do |batch|
        PlayerOwnership.upsert_all(batch, unique_by: :index_player_ownerships_on_player_and_period,
                                   record_timestamps: true)
      end

      rows.size
    end

    # Backfills a completed season. Only past seasons carry weekly history --
    # the current one answers null for weeks that have not happened yet, which
    # simply yields nothing for those weeks.
    def backfill(season:, league_type: 0, season_type: "regular", weeks: PlayerProjection::REGULAR_SEASON_WEEKS)
      weeks.sum do |week|
        call(season: season, week: week, league_type: league_type, season_type: season_type)
      end
    end

    private

    def rows_for(payload, season, season_type, week, league_type)
      player_ids = Player.pluck(:sleeper_player_id, :id).to_h
      captured_at = Time.current

      payload.filter_map do |sleeper_player_id, entry|
        next unless entry.is_a?(Hash)

        player_id = player_ids[sleeper_player_id.to_s]
        next if player_id.nil?

        { player_id: player_id, season: season.to_s, season_type: season_type,
          week: week, league_type: league_type,
          owned: entry["owned"], started: entry["started"], captured_at: captured_at }
      end
    end
  end
end

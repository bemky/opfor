module SleeperSync
  # Pulls Sleeper's global player dictionary and the trending add/drop counts.
  #
  # The dictionary is several megabytes and only regenerated daily, so #call
  # is a no-op unless the local copy is stale (or +force+ is passed).
  class PlayerSync
    BATCH_SIZE = 1_000

    attr_reader :client, :positions

    def initialize(client: SleeperSync.client, positions: Player::FANTASY_POSITIONS)
      @client = client
      @positions = positions
    end

    def call(force: false)
      return 0 unless force || stale?

      rows = client.players("nfl").filter_map { |sleeper_player_id, payload| row_for(sleeper_player_id, payload) }

      rows.each_slice(BATCH_SIZE) do |batch|
        Player.upsert_all(batch, unique_by: :sleeper_player_id, record_timestamps: true)
      end

      rows.size
    end

    # Snapshots Sleeper's trending adds/drops. Cheap enough to run often.
    def sync_trends(type: "add", lookback_hours: 24, limit: 200)
      trending = client.trending_players(type: type, lookback_hours: lookback_hours, limit: limit)
      return 0 if trending.blank?

      players = Player.where(sleeper_player_id: trending.map { |t| t["player_id"] }).index_by(&:sleeper_player_id)
      captured_at = Time.current

      rows = trending.filter_map do |entry|
        player = players[entry["player_id"]]
        next if player.nil?

        { player_id: player.id, trend_type: type, lookback_hours: lookback_hours,
          count: entry["count"].to_i, captured_at: captured_at }
      end
      return 0 if rows.empty?

      PlayerTrend.upsert_all(rows, unique_by: :index_player_trends_on_player_and_type,
                             record_timestamps: true)
      rows.size
    end

    def stale?
      last_sync = Player.maximum(:updated_at)
      last_sync.nil? || last_sync < SleeperSync::PLAYER_STALE_AFTER.ago
    end

    private

    def row_for(sleeper_player_id, payload)
      return nil unless payload.is_a?(Hash)

      position = payload["position"]
      return nil if positions.present? && !positions.include?(position)

      {
        sleeper_player_id: sleeper_player_id,
        first_name: payload["first_name"],
        last_name: payload["last_name"],
        full_name: payload["full_name"].presence || [ payload["first_name"], payload["last_name"] ].compact_blank.join(" "),
        search_full_name: payload["search_full_name"],
        position: position,
        fantasy_positions: Array(payload["fantasy_positions"]),
        nfl_team: payload["team"],
        status: payload["status"],
        injury_status: payload["injury_status"],
        depth_chart_position: payload["depth_chart_position"],
        depth_chart_order: payload["depth_chart_order"],
        age: payload["age"],
        years_exp: payload["years_exp"],
        number: payload["number"],
        search_rank: payload["search_rank"],
        active: payload["active"] != false
      }
    end
  end
end

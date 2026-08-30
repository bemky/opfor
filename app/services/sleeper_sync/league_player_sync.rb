module SleeperSync
  # Pulls per-league player state -- above all waiver_clears_at, which is the
  # only signal separating a player on waivers from a plain free agent.
  class LeaguePlayerSync
    BATCH_SIZE = 500

    # Sleeper mixes units inside one settings blob: waiver_clears_at and
    # last_added are Unix *seconds*, last_substituted_as_starter is
    # *milliseconds*. Anything past this bound has to be milliseconds -- as
    # seconds it would land in the year 5138.
    MILLISECOND_BOUND = 100_000_000_000

    attr_reader :client

    def initialize(client: SleeperSync.graph_client)
      @client = client
    end

    def call(league)
      payload = client.league_players(league.sleeper_league_id)
      return 0 if payload.blank?

      rows = rows_for(league, payload)

      if rows.any?
        rows.each_slice(BATCH_SIZE) do |batch|
          LeaguePlayer.upsert_all(batch, unique_by: [ :league_id, :player_id ],
                                  record_timestamps: true)
        end
      end

      # State that has aged out stops being returned; drop it rather than
      # leaving a cleared waiver hanging around.
      league.league_players.where.not(player_id: rows.map { |row| row[:player_id] }).delete_all

      rows.size
    end

    private

    def rows_for(league, payload)
      player_ids = Player.pluck(:sleeper_player_id, :id).to_h

      payload.filter_map do |entry|
        player_id = player_ids[entry["player_id"].to_s]
        next if player_id.nil?

        settings = entry["settings"] || {}

        { league_id: league.id, player_id: player_id,
          waiver_clears_at: timestamp(settings["waiver_clears_at"]),
          last_added_at: timestamp(settings["last_added"]),
          last_started_at: timestamp(settings["last_substituted_as_starter"]),
          settings: settings }
      end
    end

    def timestamp(value)
      return nil if value.blank?

      value = value.to_i
      value >= MILLISECOND_BOUND ? Time.zone.at(value / 1000.0) : Time.zone.at(value)
    end
  end
end

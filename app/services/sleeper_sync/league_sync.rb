module SleeperSync
  # Pulls league records: either every league a manager plays in for a season,
  # or one league by id.
  class LeagueSync
    attr_reader :client

    def initialize(client: SleeperSync.client)
      @client = client
    end

    # Returns the manager's leagues for the season, newly synced.
    def sync_for_manager(manager, season: nil)
      season ||= current_season
      payloads = client.leagues_for_user(manager.sleeper_user_id, season: season)
      leagues = payloads.map { |payload| upsert(payload) }

      # Membership lives on teams, so the manager's league list is only
      # complete once each league's users have been pulled in.
      leagues.each { |league| RosterSync.new(client: client).call(league) }
      manager.update!(leagues_synced_at: Time.current)

      leagues
    end

    def sync_by_id(sleeper_league_id)
      payload = client.league(sleeper_league_id)
      return nil if payload.blank?

      upsert(payload)
    end

    def upsert(payload)
      settings = payload["settings"] || {}

      league = League.find_or_initialize_by(sleeper_league_id: payload["league_id"])
      league.assign_attributes(
        name: payload["name"],
        season: payload["season"].to_s,
        season_type: payload["season_type"],
        sport: payload["sport"] || "nfl",
        status: payload["status"],
        avatar: payload["avatar"],
        draft_id: payload["draft_id"],
        previous_league_id: payload["previous_league_id"],
        total_rosters: payload["total_rosters"],
        waiver_type: settings["waiver_type"],
        waiver_budget: settings["waiver_budget"],
        waiver_day_of_week: settings["waiver_day_of_week"],
        waiver_clear_days: settings["waiver_clear_days"],
        settings: settings,
        scoring_settings: payload["scoring_settings"] || {},
        roster_positions: payload["roster_positions"] || []
      )
      league.save!
      league
    end

    def current_season
      client.state("nfl")&.dig("season") || Date.current.year.to_s
    end
  end
end

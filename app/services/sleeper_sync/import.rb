module SleeperSync
  # The entry point the controllers and rake tasks use. Orders the individual
  # syncs so the player pool always exists before rosters try to reference it.
  class Import
    attr_reader :client

    def initialize(client: SleeperSync.client)
      @client = client
    end

    # Looks a manager up by username and pulls their leagues, teams and
    # rosters for the season. Returns the Manager, or nil if Sleeper has no
    # such user.
    def manager(username, season: nil)
      manager = ManagerSync.new(client: client).call(username)
      return nil if manager.nil?

      players
      LeagueSync.new(client: client).sync_for_manager(manager, season: season)
      manager
    end

    # Re-pulls one league's settings, teams, rosters and the free-agent
    # signals that go with them.
    def league(league)
      players
      LeagueSync.new(client: client).sync_by_id(league.sleeper_league_id)
      RosterSync.new(client: client).call(league.reload)
      trends
      league.reload
    end

    def players(force: false)
      PlayerSync.new(client: client).call(force: force)
    end

    def trends
      sync = PlayerSync.new(client: client)
      sync.sync_trends(type: "add")
      sync.sync_trends(type: "drop")
    end
  end
end

module SleeperSync
  # The entry point the controllers and rake tasks use. Orders the individual
  # syncs so the player pool always exists before rosters try to reference it.
  class Import
    attr_reader :client, :projections_client, :research_client, :graph_client

    def initialize(client: SleeperSync.client,
                   projections_client: SleeperSync.projections_client,
                   research_client: SleeperSync.research_client,
                   graph_client: SleeperSync.graph_client)
      @client = client
      @projections_client = projections_client
      @research_client = research_client
      @graph_client = graph_client
    end

    # Looks a manager up by username and pulls their leagues, teams and
    # rosters for the season. Returns the Manager, or nil if Sleeper has no
    # such user.
    def manager(username, season: nil)
      manager = ManagerSync.new(client: client).call(username)
      return nil if manager.nil?

      players
      LeagueSync.new(client: client).sync_for_manager(manager, season: season)
      manager.leagues.reload.each do |league|
        league_players(league)
        ownership(league)
        build_projections(league)
      end
      manager
    end

    # Re-pulls one league's settings, teams, rosters and the free-agent
    # signals that go with them.
    def league(league)
      players
      LeagueSync.new(client: client).sync_by_id(league.sleeper_league_id)
      RosterSync.new(client: client).call(league.reload)
      trends
      league_players(league)
      ownership(league)
      actual_claims(league)
      build_projections(league)
      league.reload
    end

    # What the league really bid, once waivers have processed. Cheap: one
    # request per week.
    def actual_claims(league, through_week: nil)
      WaiverTransactionSync.new(client: client)
                           .backfill(league, through_week: through_week || current_week)
    end

    # Waiver clear times and other per-league player state. A couple of dozen
    # rows, so it rides along with every league sync.
    def league_players(league)
      LeaguePlayerSync.new(client: graph_client).call(league)
    end

    # One small request, so it rides along with every league sync.
    def ownership(league, week: nil)
      OwnershipSync.new(client: research_client)
                   .call(season: league.season, week: week || current_week,
                         league_type: league.sleeper_league_type)
    end

    def players(force: false)
      PlayerSync.new(client: client).call(force: force)
    end

    def trends
      sync = PlayerSync.new(client: client)
      sync.sync_trends(type: "add")
      sync.sync_trends(type: "drop")
    end

    # The expensive one: a request per week at a couple of megabytes each.
    # Belongs in a rake task or a nightly job, never in a web request.
    def projections(season: nil, from_week: nil)
      season ||= current_season
      from_week ||= current_week

      ProjectionSync.new(client: projections_client).call(season: season, from_week: from_week)
    end

    # Cheap: re-scores what ProjectionSync already stored using this league's
    # own scoring_settings.
    def build_projections(league, week: nil)
      LeagueProjectionBuilder.new.call(league, week: week || current_week, season: league.season)
    end

    # Sleeper's own idea of the current week, which is the one waivers are
    # being bid for.
    def current_week
      @current_week ||= state&.dig("week").presence || 1
    end

    def current_season
      @current_season ||= state&.dig("season").presence || Date.current.year.to_s
    end

    private

    def state
      return @state if defined?(@state)

      @state = client.state("nfl")
    end
  end
end

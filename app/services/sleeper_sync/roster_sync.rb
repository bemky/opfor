module SleeperSync
  # Pulls one league's teams (Sleeper "league users") and rosters, including
  # which players sit on each roster.
  class RosterSync
    attr_reader :client

    def initialize(client: SleeperSync.client)
      @client = client
    end

    def call(league)
      teams = sync_teams(league)
      sync_rosters(league, teams)
      league.update!(rosters_synced_at: Time.current)
      league
    end

    private

    # Returns teams keyed by sleeper_user_id so rosters can find their owner.
    def sync_teams(league)
      manager_sync = ManagerSync.new(client: client)

      client.league_users(league.sleeper_league_id).each_with_object({}) do |payload, teams|
        manager = manager_sync.upsert(payload)
        metadata = payload["metadata"] || {}

        team = league.teams.find_or_initialize_by(sleeper_user_id: payload["user_id"])
        team.assign_attributes(
          manager: manager,
          display_name: payload["display_name"],
          team_name: metadata["team_name"],
          avatar: payload["avatar"],
          is_owner: payload["is_owner"].present?,
          metadata: metadata
        )
        team.save!

        teams[team.sleeper_user_id] = team
      end
    end

    def sync_rosters(league, teams)
      client.league_rosters(league.sleeper_league_id).each do |payload|
        settings = payload["settings"] || {}

        roster = league.rosters.find_or_initialize_by(sleeper_roster_id: payload["roster_id"])
        roster.assign_attributes(
          team: teams[payload["owner_id"]],
          owner_sleeper_user_id: payload["owner_id"],
          wins: settings["wins"].to_i,
          losses: settings["losses"].to_i,
          ties: settings["ties"].to_i,
          points_for: points(settings["fpts"], settings["fpts_decimal"]),
          points_against: points(settings["fpts_against"], settings["fpts_against_decimal"]),
          waiver_budget_used: settings["waiver_budget_used"].to_i,
          waiver_position: settings["waiver_position"],
          total_moves: settings["total_moves"].to_i,
          settings: settings
        )
        roster.save!

        sync_roster_players(roster, payload)
      end
    end

    def sync_roster_players(roster, payload)
      starters = Array(payload["starters"]).compact
      reserve = Array(payload["reserve"]).compact
      taxi = Array(payload["taxi"]).compact
      all_ids = (Array(payload["players"]).compact + starters + reserve + taxi).uniq

      players_by_sleeper_id = Player.where(sleeper_player_id: all_ids).index_by(&:sleeper_player_id)
      kept_player_ids = []

      all_ids.each do |sleeper_player_id|
        # Players we have not imported (Sleeper lists plenty of non-fantasy
        # bodies) simply do not get a roster row.
        player = players_by_sleeper_id[sleeper_player_id]
        next if player.nil?

        roster_player = roster.roster_players.find_or_initialize_by(player: player)
        roster_player.update!(
          starter: starters.include?(sleeper_player_id),
          reserve: reserve.include?(sleeper_player_id),
          taxi: taxi.include?(sleeper_player_id)
        )
        kept_player_ids << player.id
      end

      roster.roster_players.where.not(player_id: kept_player_ids).delete_all
    end

    # Sleeper splits fantasy points into whole and decimal parts.
    def points(whole, decimal)
      BigDecimal(whole.to_i.to_s) + (BigDecimal(decimal.to_i.to_s) / 100)
    end
  end
end

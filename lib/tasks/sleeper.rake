namespace :sleeper do
  desc "Import a Sleeper user's leagues, teams and rosters: rake 'sleeper:import[username,2025]'"
  task :import, [ :username, :season ] => :environment do |_task, args|
    username = args[:username].presence || abort("Usage: rake 'sleeper:import[username,season]'")

    manager = SleeperSync::Import.new.manager(username, season: args[:season].presence)
    abort("Sleeper does not know a user named #{username}") if manager.nil?

    puts "Imported #{manager.name} (#{manager.sleeper_user_id})"
    manager.leagues.reload.each do |league|
      puts "  #{league.display_name} -- #{league.rosters.count} rosters, " \
           "#{league.free_agents.count} free agents"
    end
  end

  desc "Refresh one league by its Sleeper id"
  task :refresh_league, [ :league_id ] => :environment do |_task, args|
    league = League.find_by!(sleeper_league_id: args[:league_id])
    SleeperSync::Import.new.league(league)
    puts "Refreshed #{league.display_name}"
  end

  desc "Refresh the global player dictionary (Sleeper regenerates it daily)"
  task players: :environment do
    count = SleeperSync::Import.new.players(force: true)
    puts "Upserted #{count} players"
  end

  desc "Pull projections for the rest of the season: rake 'sleeper:projections[2026,1]'"
  task :projections, [ :season, :from_week ] => :environment do |_task, args|
    import = SleeperSync::Import.new
    season = args[:season].presence || import.current_season
    from_week = (args[:from_week].presence || import.current_week).to_i

    puts "Pulling projections for #{season}, weeks #{from_week}-18 plus the season total..."
    written = import.projections(season: season, from_week: from_week)
    puts "Stored #{written} projection rows"

    League.for_season(season).find_each do |league|
      count = import.build_projections(league, week: from_week)
      puts "  scored #{count} players for #{league.display_name}"
    end
  end

  desc "Snapshot Sleeper-wide roster% / start%: rake 'sleeper:ownership[2026,1,0]'"
  task :ownership, [ :season, :week, :league_type ] => :environment do |_task, args|
    import = SleeperSync::Import.new
    season = args[:season].presence || import.current_season
    week = (args[:week].presence || import.current_week).to_i

    league_types = if args[:league_type].present?
                     [ args[:league_type].to_i ]
    else
                     League.for_season(season).map(&:sleeper_league_type).uniq.presence || [ 0 ]
    end

    league_types.each do |league_type|
      count = SleeperSync::OwnershipSync.new
                                        .call(season: season, week: week, league_type: league_type)
      puts "league_type #{league_type}: #{count} players"
    end
  end

  desc "Backfill a completed season's weekly ownership: rake 'sleeper:ownership_history[2025,0]'"
  task :ownership_history, [ :season, :league_type ] => :environment do |_task, args|
    season = args[:season].presence || abort("Usage: rake 'sleeper:ownership_history[season,league_type]'")
    league_type = args[:league_type].to_i

    count = SleeperSync::OwnershipSync.new.backfill(season: season, league_type: league_type)
    puts "Stored #{count} ownership rows for #{season} (league_type #{league_type})"
  end

  desc "Snapshot trending adds and drops"
  task trends: :environment do
    SleeperSync::Import.new.trends
    puts "Captured #{PlayerTrend.count} trend rows"
  end
end

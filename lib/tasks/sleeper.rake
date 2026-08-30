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

  desc "Snapshot trending adds and drops"
  task trends: :environment do
    SleeperSync::Import.new.trends
    puts "Captured #{PlayerTrend.count} trend rows"
  end
end

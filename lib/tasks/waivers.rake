namespace :waivers do
  desc "Predict every team's waiver claims: rake 'waivers:predict[league_id,week]'"
  task :predict, [ :league_id, :week ] => :environment do |_task, args|
    league_id = args[:league_id].presence || abort("Usage: rake 'waivers:predict[league_id,week]'")
    league = League.find_by!(sleeper_league_id: league_id)
    week = args[:week].presence&.to_i

    count = PredictWaiverClaimsJob.new.perform(league, week: week)
    puts "Predicted #{count} claims for #{league.display_name}"

    WaiverClaim.where(league: league).includes(:roster, :add_player, :drop_player)
               .costliest_first.each do |claim|
      puts format("  %-22s $%-4d %-22s drop %-22s (p%d)", claim.roster.name, claim.amount,
                  claim.add_player.name, claim.drop_player&.name || "—", claim.priority)
    end
  end

  desc "Print the context one team would be given, without calling the model"
  task :context, [ :league_id, :roster_id, :week ] => :environment do |_task, args|
    league = League.find_by!(sleeper_league_id: args[:league_id])
    week = (args[:week].presence || SleeperSync::Import.new.current_week).to_i
    roster = league.rosters.find_by!(sleeper_roster_id: args[:roster_id])

    puts JSON.pretty_generate(Waivers::Snapshot.new(league, week: week).context_for(roster))
  end
end

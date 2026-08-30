namespace :waivers do
  desc "Predict every team's waiver claims: rake 'waivers:predict[league_id,week]'"
  task :predict, [ :league_id, :week ] => :environment do |_task, args|
    league_id = args[:league_id].presence || abort("Usage: rake 'waivers:predict[league_id,week]'")
    league = League.find_by!(sleeper_league_id: league_id)
    week = args[:week].presence&.to_i

    week ||= SleeperSync::Import.new.current_week
    if (existing = WaiverPredictionRun.current_for(league, week))
      abort("A run for week #{week} started #{existing.started_at} is still going.")
    end

    run = WaiverPredictionRun.open_for(league, week: week)
    # Inline rather than queued: a rake task that returns before the work is
    # done cannot print the results.
    run.waiver_prediction_teams.includes(:roster).each do |team|
      print "  #{team.roster.name}... "
      PredictTeamWaiverClaimsJob.predict(team)
      puts team.reload.failed? ? "failed" : "#{team.claims_count} claims"
    end
    run.reload

    puts "Predicted #{run.claims_count} claims for #{league.display_name} " \
         "(#{run.teams_predicted} teams, #{run.teams_failed} failed, " \
         "#{run.total_tokens} tokens)"

    run.waiver_claims.includes(:roster, :add_player, :drop_player)
       .costliest_first.each do |claim|
      puts format("  %-22s $%-4d %-22s drop %-22s (p%d)", claim.roster.name, claim.amount,
                  claim.add_player.name, claim.drop_player&.name || "—", claim.priority)
    end
  end

  desc "Pull the claims a league really submitted: rake 'waivers:actual[league_id,through_week]'"
  task :actual, [ :league_id, :through_week ] => :environment do |_task, args|
    league = League.find_by!(sleeper_league_id: args[:league_id])
    through = (args[:through_week].presence || SleeperSync::Import.new.current_week).to_i

    count = SleeperSync::WaiverTransactionSync.new.backfill(league, through_week: through)
    puts "Stored #{count} actual claims through week #{through}"

    league.actual_waiver_claims.includes(:roster, :add_player, :waiver_claim)
          .costliest_first.limit(25).each do |claim|
      puts format("  wk%-2d %-22s $%-4d %-20s %-8s predicted %-6s %s", claim.week,
                  claim.roster.name, claim.amount, claim.add_player.name, claim.status,
                  claim.predicted_amount ? "$#{claim.predicted_amount}" : "—",
                  claim.outcome || "")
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

# Predicts every team's waiver claims for one league and week.
#
# One model call per team, run serially -- eighteen teams at a few seconds
# each is a couple of minutes, and running them in parallel would only trade
# that for rate limits.
class PredictWaiverClaimsJob < ApplicationJob
  queue_as :default

  def perform(league, week: nil, client: nil)
    week ||= SleeperSync::Import.new.current_week
    snapshot = Waivers::Snapshot.new(league, week: week)

    unless snapshot.any_candidates?
      Rails.logger.info("[waivers] #{league.display_name}: nobody on waivers, nothing to predict")
      return 0
    end

    predictor = Waivers::Predictor.new(snapshot, **(client ? { client: client } : {}))

    league.rosters.sum do |roster|
      claims = predictor.call(roster)
      Rails.logger.info("[waivers] #{roster.name}: #{claims.size} claims")
      claims.size
    rescue Claude::Error => e
      # One manager's prediction failing should not lose the other seventeen.
      Rails.logger.error("[waivers] #{roster.name}: #{e.message}")
      0
    end
  end
end

# Opens a prediction run for a league and queues one job per team.
#
# Takes a WaiverPredictionRun rather than a league: the run is what makes a
# second attempt safe. .start_for refuses to open another while one is
# genuinely in flight, since every run costs real money.
class PredictWaiverClaimsJob < ApplicationJob
  queue_as :default

  # Returns [run, started] so a caller can tell a fresh run from one already
  # going.
  def self.start_for(league, week: nil)
    week ||= SleeperSync::Import.new.current_week
    existing = WaiverPredictionRun.current_for(league, week)
    return [ existing, false ] if existing

    run = WaiverPredictionRun.open_for(league, week: week)

    # Nobody to bid on means nothing to ask, and eighteen calls that would all
    # answer with an empty array are eighteen calls not worth paying for.
    if Waivers::Snapshot.new(league, week: week).any_candidates?
      run.waiver_prediction_teams.each { |team| PredictTeamWaiverClaimsJob.perform_later(team) }
    else
      run.waiver_prediction_teams.update_all(status: "completed", finished_at: Time.current)
      run.roll_up!
      Rails.logger.info("[waivers] #{league.display_name}: nobody on waivers, nothing to predict")
    end

    [ run, true ]
  end
end

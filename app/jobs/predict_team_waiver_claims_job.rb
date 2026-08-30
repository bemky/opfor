# Predicts one team's waiver claims.
#
# One job per team rather than one per league: a single model call is a few
# seconds, so eighteen of them run in whatever concurrency the queue allows
# instead of end to end, and a team can be re-predicted on its own without
# redoing the other seventeen.
#
# The claims are replaced within the run, so re-running a team supersedes its
# previous answer rather than adding to it.
class PredictTeamWaiverClaimsJob < ApplicationJob
  queue_as :default

  # No client argument: job arguments have to survive serialisation, and the
  # adapter does not. Injecting one is Waivers.client=, or .predict directly.
  def perform(team)
    self.class.predict(team)
  end

  # Shared with the rake task, which runs teams inline rather than queueing.
  def self.predict(team, client: nil)
    return team if team.finished? && team.completed?

    team.start!
    run = team.waiver_prediction_run
    snapshot = Waivers::Snapshot.new(run.league, week: run.week)

    predictor = Waivers::Predictor.new(snapshot, run: run, team: team,
                                       **(client ? { client: client } : {}))
    claims = predictor.call(team.roster)
    response = predictor.last_response
    usage = response.try(:usage) || {}

    # Adapters that report no usage leave these nil rather than zero:
    # unmeasured is not the same as free.
    reported_output = usage["candidatesTokenCount"] || usage["thoughtsTokenCount"]
    output_tokens = if reported_output
                      usage["candidatesTokenCount"].to_i + usage["thoughtsTokenCount"].to_i
    end

    team.complete!(
      claims_count: claims.size,
      cost_usd: response.cost_usd,
      model: response.model,
      prompt_tokens: usage["promptTokenCount"],
      output_tokens: output_tokens
    )
    Rails.logger.info("[waivers] #{team.roster.name}: #{claims.size} claims")
  rescue *Waivers.recoverable_errors => e
    # One manager's prediction failing must not cost the other seventeen, and
    # the reason belongs on the row rather than only in the log.
    team.fail!("#{e.class.name.demodulize}: #{e.message}")
    Rails.logger.error("[waivers] #{team.roster.name}: #{e.message}")
  rescue StandardError => e
    team.fail!("#{e.class.name.demodulize}: #{e.message}")
    raise
  ensure
    team.waiver_prediction_run.roll_up!
  end
end

# Predicts every team's waiver claims for one league and week.
#
# One model call per team, run serially -- eighteen teams at a few seconds
# each is a couple of minutes, and running them in parallel would only trade
# that for rate limits.
#
# Takes a WaiverPredictionRun rather than a league: the run is what makes a
# second invocation safe. Claims are written against it, so a half-finished
# pass is never read as the current picture, and .start_for refuses to open a
# second run while one is genuinely in flight.
class PredictWaiverClaimsJob < ApplicationJob
  queue_as :default

  # Opens a run and enqueues the work, or returns the run already going.
  # Returns [run, started] so a caller can tell the difference.
  def self.start_for(league, week: nil)
    week ||= SleeperSync::Import.new.current_week
    existing = WaiverPredictionRun.current_for(league, week)
    return [ existing, false ] if existing

    run = WaiverPredictionRun.create!(league: league, week: week, started_at: Time.current)
    perform_later(run)
    [ run, true ]
  end

  def perform(run, client: nil)
    league = run.league
    snapshot = Waivers::Snapshot.new(league, week: run.week)

    unless snapshot.any_candidates?
      run.complete!(teams_total: league.rosters.count)
      Rails.logger.info("[waivers] #{league.display_name}: nobody on waivers, nothing to predict")
      return run
    end

    predictor = Waivers::Predictor.new(snapshot, run: run, **(client ? { client: client } : {}))
    predicted = failed = claims = 0
    cost = nil
    model = nil
    prompt_tokens = output_tokens = 0
    # Kept so the run can say *why* it went nowhere. Counting failures
    # without recording one leaves the page reporting an empty result with no
    # way to tell a quiet week from a broken API key.
    reasons = []

    league.rosters.each do |roster|
      rows = predictor.call(roster)
      predicted += 1
      claims += rows.size
      # Billed per call, not per claim: a team predicted to sit the week out
      # cost exactly as much to ask as one that bid five times. An adapter
      # that cannot price the model leaves this nil, which must stay nil
      # rather than summing to $0.00 -- unknown is not free.
      if (spent = predictor.last_response.cost_usd)
        cost = cost.to_f + spent
      end
      # Not every adapter reports usage; the CLI one does not.
      if (usage = predictor.last_response.try(:usage))
        prompt_tokens += usage["promptTokenCount"].to_i
        output_tokens += usage["candidatesTokenCount"].to_i + usage["thoughtsTokenCount"].to_i
      end
      model ||= predictor.last_response.model
      Rails.logger.info("[waivers] #{roster.name}: #{rows.size} claims")
    rescue *Waivers.recoverable_errors => e
      # One manager's prediction failing should not lose the other seventeen.
      failed += 1
      reasons << "#{e.class.name.demodulize}: #{e.message}"
      Rails.logger.error("[waivers] #{roster.name}: #{e.message}")
    end

    run.finish!({ teams_total: league.rosters.count, teams_predicted: predicted,
                  teams_failed: failed, claims_count: claims,
                  cost_usd: cost&.round(4), model: model,
                  prompt_tokens: prompt_tokens.positive? ? prompt_tokens : nil,
                  output_tokens: output_tokens.positive? ? output_tokens : nil },
                error: reasons.tally.max_by(&:last)&.first)
    run
  rescue StandardError => e
    run.fail!(e.message)
    raise
  end
end

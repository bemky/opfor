class WaiverClaimsController < ApplicationController
  include LeagueScoped

  def index
    @week = params[:week].presence&.to_i || latest_week
    @run = displayed_run
    @in_progress = WaiverPredictionRun.current_for(@league, @week)
    @claims = (@run&.waiver_claims || WaiverClaim.none)
              .includes(:roster, :add_player, :drop_player, :actual_waiver_claim)
              .costliest_first
    @by_roster = @claims.group_by(&:roster)
    @unpredicted = @league.actual_waiver_claims.for_week(@week).unpredicted
                          .includes(:roster, :add_player).costliest_first
    @weeks = @league.waiver_prediction_runs.distinct.pluck(:week).sort
    @on_waivers = Player.on_waivers_in(@league).count
  end

  # Kicks off a prediction run. Refuses to open a second one while a run for
  # the same week is genuinely in flight -- every run costs real money, and a
  # double-click would otherwise buy the same answer twice.
  def predict
    week = params[:week].presence&.to_i
    run, started = PredictWaiverClaimsJob.start_for(@league, week: week)

    notice = if started
               "Predicting bids for week #{run.week}. This takes a couple of minutes."
    else
               "A run for week #{run.week} is already going, started " \
               "#{helpers.time_ago_in_words(run.started_at)} ago."
    end

    redirect_to league_waiver_claims_path(@league, week: run.week), notice: notice
  end

  private

  def latest_week
    @league.waiver_prediction_runs.maximum(:week) || SleeperSync::Import.new.current_week
  end

  # The newest finished run: a half-written one must never read as current.
  def displayed_run
    @league.waiver_prediction_runs.for_week(@week).finished.newest_first.first
  end
end

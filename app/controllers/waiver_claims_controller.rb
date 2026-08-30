class WaiverClaimsController < ApplicationController
  include LeagueScoped

  def index
    @week = params[:week].presence&.to_i || latest_week
    @in_progress = WaiverPredictionRun.current_for(@league, @week)
    # A run still working is worth watching, so prefer it over the last
    # finished one; the claims table only shows the finished picture.
    @run = @in_progress || displayed_run
    @finished_run = displayed_run

    @teams = (@run&.waiver_prediction_teams || WaiverPredictionTeam.none)
             .includes(:roster).to_a.sort_by { |team| team.roster.name.downcase }
    @claims = (@finished_run&.waiver_claims || WaiverClaim.none)
              .includes(:roster, :add_player, :drop_player, :actual_waiver_claim)
              .costliest_first
    @claims_by_roster = @claims.group_by(&:roster_id)
    @unpredicted = @league.actual_waiver_claims.for_week(@week).unpredicted
                          .includes(:roster, :add_player).costliest_first
    @weeks = @league.waiver_prediction_runs.distinct.pluck(:week).sort
    @on_waivers = Player.on_waivers_in(@league).count
  end

  # Kicks off a prediction run: one job per team. Refuses to open a second
  # while a run for the same week is genuinely in flight -- every run costs
  # real money, and a double-click would otherwise buy the same answer twice.
  def predict
    week = params[:week].presence&.to_i
    run, started = PredictWaiverClaimsJob.start_for(@league, week: week)

    notice = if started
               "Queued #{pluralize(run.waiver_prediction_teams.count, 'team')} for week #{run.week}."
    else
               "A run for week #{run.week} is already going, started " \
               "#{helpers.time_ago_in_words(run.started_at)} ago."
    end

    redirect_to league_waiver_claims_path(@league, week: run.week), notice: notice
  end

  # Exactly what one team's prediction was built from.
  def context
    @week = params[:week].presence&.to_i || latest_week
    @roster = @league.rosters.find(params[:roster_id])
    @team = team_record

    return redirect_to league_waiver_claims_path(@league, week: @week),
                       alert: "No stored context for #{@roster.name} in that run." if @team.nil?

    @claims = @team.claims.includes(:add_player, :drop_player)
  end

  private

  def pluralize(count, noun) = helpers.pluralize(count, noun)

  def latest_week
    @league.waiver_prediction_runs.maximum(:week) || SleeperSync::Import.new.current_week
  end

  # The newest finished run: a half-written one must never read as current.
  def displayed_run
    @league.waiver_prediction_runs.for_week(@week).finished.newest_first.first
  end

  def team_record
    run = WaiverPredictionRun.current_for(@league, @week) || displayed_run
    run&.waiver_prediction_teams&.where.not(user_prompt: nil)&.find_by(roster: @roster)
  end
end

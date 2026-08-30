class LeaguesController < ApplicationController
  FREE_AGENT_LIMIT = 100
  SORTS = {
    "next_week" => "Next week",
    "ros" => "Rest of season",
    "owned" => "Rostered %",
    "started" => "Started %",
    "trending" => "Trending adds"
  }.freeze
  DEFAULT_SORT = "next_week".freeze

  before_action :set_league

  def show
    @rosters = @league.rosters.includes(team: :manager).ordered
    @position = params[:position].presence
    @positions = @league.eligible_positions
    @sorts = SORTS
    @sort = SORTS.key?(params[:sort]) ? params[:sort] : DEFAULT_SORT
    @ownership_week = ownership_week
    @free_agents = free_agents
  end

  def refresh
    SleeperSync::Import.new.league(@league)
    redirect_to league_path(@league), notice: "Refreshed from Sleeper."
  rescue Sleeper::Error => e
    redirect_to league_path(@league), alert: "Could not reach Sleeper: #{e.message}"
  end

  private

  def set_league
    @league = League.find_by!(sleeper_league_id: params[:sleeper_league_id])
  end

  # Join on the latest snapshot we hold rather than on the calendar week, so
  # the board still shows numbers before this week's snapshot is taken.
  def ownership_week
    PlayerOwnership.latest_week(season: @league.season,
                               league_type: @league.sleeper_league_type)
  end

  # The waiver board: unrostered players, ranked by whichever signal the
  # manager is shopping on. Projections are scored in this league's own
  # settings, so the ordering differs league to league for the same player.
  def free_agents
    scope = @league.free_agents
                   .where(position: @positions)
                   .at_position(@position)
                   .with_trend
                   .with_league_projection(@league)
                   .with_ownership(season: @league.season, week: @ownership_week,
                                   league_type: @league.sleeper_league_type)

    case @sort
    when "ros"      then scope.best_rest_of_season_first
    when "owned"    then scope.most_rostered_first
    when "started"  then scope.most_started_first
    when "trending" then scope.most_wanted_first
    else                 scope.best_next_week_first
    end.limit(FREE_AGENT_LIMIT)
  end
end

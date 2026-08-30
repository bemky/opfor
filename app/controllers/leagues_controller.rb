class LeaguesController < ApplicationController
  FREE_AGENT_LIMIT = 100
  SORTS = {
    "next_week" => "Next week",
    "ros" => "Rest of season",
    "trending" => "Trending adds"
  }.freeze
  DEFAULT_SORT = "next_week".freeze

  before_action :set_league

  def show
    @rosters = @league.rosters.includes(team: :manager).ordered
    @position = params[:position].presence
    @positions = Player::FANTASY_POSITIONS
    @sorts = SORTS
    @sort = SORTS.key?(params[:sort]) ? params[:sort] : DEFAULT_SORT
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

  # The waiver board: unrostered players, ranked by whichever signal the
  # manager is shopping on. Projections are scored in this league's own
  # settings, so the ordering differs league to league for the same player.
  def free_agents
    scope = @league.free_agents
                   .fantasy_relevant
                   .at_position(@position)
                   .with_trend
                   .with_league_projection(@league)

    case @sort
    when "ros"      then scope.best_rest_of_season_first
    when "trending" then scope.most_wanted_first
    else                 scope.best_next_week_first
    end.limit(FREE_AGENT_LIMIT)
  end
end

class LeaguesController < ApplicationController
  FREE_AGENT_LIMIT = 100

  before_action :set_league

  def show
    @rosters = @league.rosters.includes(team: :manager).ordered
    @position = params[:position].presence
    @positions = Player::FANTASY_POSITIONS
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

  # The waiver board: unrostered players, most-added first, since that is the
  # pool every team in the league is bidding from.
  def free_agents
    @league.free_agents
           .fantasy_relevant
           .at_position(@position)
           .with_trend
           .most_wanted_first
           .limit(FREE_AGENT_LIMIT)
  end
end

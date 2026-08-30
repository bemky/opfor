class LeaguesController < ApplicationController
  include LeagueScoped

  # The league overview: settings, sync state, and the headline numbers that
  # the teams and free-agent pages break down.
  def show
    @rosters = @league.rosters.includes(team: :manager).ordered
    @free_agent_count = @league.free_agents.where(position: @league.eligible_positions).count
    @ownership_week = PlayerOwnership.latest_week(season: @league.season,
                                                 league_type: @league.sleeper_league_type)
    @projected_count = @league.league_projections.for_season(@league.season).count
  end

  def refresh
    SleeperSync::Import.new.league(@league)
    redirect_back_or_to league_path(@league), notice: "Refreshed from Sleeper."
  rescue Sleeper::Error => e
    redirect_back_or_to league_path(@league), alert: "Could not reach Sleeper: #{e.message}"
  end
end

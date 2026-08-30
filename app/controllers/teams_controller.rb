class TeamsController < ApplicationController
  include LeagueScoped

  def index
    @rosters = @league.rosters.includes(team: :manager).ordered
  end
end

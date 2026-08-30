class WaiverClaimsController < ApplicationController
  include LeagueScoped

  def index
    @week = params[:week].presence&.to_i || latest_week
    @claims = @league.waiver_claims.for_week(@week)
                     .includes(:roster, :add_player, :drop_player)
                     .costliest_first
    @by_roster = @claims.group_by(&:roster)
    @weeks = @league.waiver_claims.distinct.pluck(:week).sort
    @on_waivers = Player.on_waivers_in(@league).count
  end

  private

  def latest_week
    @league.waiver_claims.maximum(:week) || SleeperSync::Import.new.current_week
  end
end

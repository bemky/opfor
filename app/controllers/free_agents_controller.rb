class FreeAgentsController < ApplicationController
  include LeagueScoped

  PER_PAGE = 20
  SORTS = {
    "next_week" => "Next week",
    "ros" => "Rest of season",
    "owned" => "Rostered %",
    "started" => "Started %",
    "trending" => "Trending adds"
  }.freeze
  DEFAULT_SORT = "next_week".freeze

  def index
    @position = params[:position].presence
    @positions = @league.eligible_positions
    @sorts = SORTS
    @sort = SORTS.key?(params[:sort]) ? params[:sort] : DEFAULT_SORT
    @ownership_week = ownership_week

    @total = candidates.count
    @per_page = PER_PAGE
    @total_pages = [ (@total / PER_PAGE.to_f).ceil, 1 ].max
    # Anything unparseable or out of range lands on a real page rather than
    # an empty one.
    @page = params[:page].to_i.clamp(1, @total_pages)

    @free_agents = page_of_free_agents
    @projections_stored = @league.league_projections.for_season(@league.season).exists?
  end

  private

  # Join on the latest snapshot we hold rather than on the calendar week, so
  # the board still shows numbers before this week's snapshot is taken.
  def ownership_week
    PlayerOwnership.latest_week(season: @league.season,
                               league_type: @league.sleeper_league_type)
  end

  # Unrostered players the league can actually start. Kept free of the
  # signal joins so counting it stays a plain query.
  def candidates
    @league.free_agents
           .where(position: @positions)
           .at_position(@position)
  end

  # The waiver board: ranked by whichever signal the manager is shopping on.
  # Projections are scored in this league's own settings, so the ordering
  # differs league to league for the same player.
  def page_of_free_agents
    scope = candidates
            .with_trend
            .with_league_projection(@league)
            .with_ownership(season: @league.season, week: @ownership_week,
                            league_type: @league.sleeper_league_type)
            .with_league_availability(@league)

    ordered(scope).limit(PER_PAGE).offset((@page - 1) * PER_PAGE)
  end

  def ordered(scope)
    case @sort
    when "ros"      then scope.best_rest_of_season_first
    when "owned"    then scope.most_rostered_first
    when "started"  then scope.most_started_first
    when "trending" then scope.most_wanted_first
    else                 scope.best_next_week_first
    end
  end
end

# Finds the league for both /leagues/:sleeper_league_id and the pages nested
# under it, which Rails prefixes as :league_sleeper_league_id.
module LeagueScoped
  extend ActiveSupport::Concern

  included do
    before_action :set_league
  end

  private

  def set_league
    id = params[:league_sleeper_league_id] || params[:sleeper_league_id]
    @league = League.find_by!(sleeper_league_id: id)
  end
end

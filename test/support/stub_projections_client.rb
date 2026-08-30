# Stand-in for Sleeper::Projections. Weekly payloads are keyed by week so a
# test can hand back different projections for different weeks.
class StubProjectionsClient
  attr_accessor :weekly_payloads, :season_payload
  attr_reader :calls

  def initialize
    @weekly_payloads = {}
    @season_payload = []
    @calls = []
  end

  def week(season:, week:, positions: nil, season_type: "regular", sport: "nfl")
    @calls << [ :week, season.to_s, week ]
    weekly_payloads[week] || []
  end

  def season(season:, positions: nil, season_type: "regular", sport: "nfl")
    @calls << [ :season, season.to_s ]
    season_payload
  end

  def weeks_requested
    calls.select { |call| call.first == :week }.map(&:last)
  end

  # Builds a payload row shaped like Sleeper's. +game_id+ is null exactly
  # when the player's team is off that week.
  def self.row(player_id, stats, last_modified: 1_788_103_260_073, game_id: "202610425")
    { "player_id" => player_id, "stats" => stats, "category" => "proj",
      "last_modified" => last_modified, "game_id" => game_id,
      "player" => { "position" => stats["position"] } }
  end
end

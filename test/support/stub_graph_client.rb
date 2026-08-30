# Stand-in for Sleeper::Graph.
class StubGraphClient
  attr_accessor :league_players_payload
  attr_reader :calls

  def initialize(payload = [])
    @league_players_payload = payload
    @calls = []
  end

  def league_players(league_id)
    @calls << league_id.to_s
    league_players_payload
  end

  # Builds a row shaped like Sleeper's.
  def self.row(player_id, settings)
    { "player_id" => player_id, "league_id" => "1", "settings" => settings, "metadata" => nil }
  end
end

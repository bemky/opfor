# Stand-in for Sleeper::Research. Payloads are keyed by [league_type, week]
# so a test can vary the cohort the way the real API does.
class StubResearchClient
  attr_accessor :payloads
  attr_reader :calls

  def initialize(default = {})
    @payloads = {}
    @default = default
    @calls = []
  end

  def ownership(season:, week: nil, league_type: nil, season_type: "regular", sport: "nfl")
    @calls << [ season.to_s, week, league_type ]
    payloads.fetch([ league_type, week ]) { payloads.fetch(league_type, @default) }
  end

  def league_types_requested
    calls.map(&:last)
  end
end

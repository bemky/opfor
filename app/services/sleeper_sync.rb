# Services that pull Sleeper API payloads into local records.
#
# Every sync is idempotent: run it twice and you get the same rows. Sleeper
# ids are the natural keys, so each sync finds-or-creates on those and then
# overwrites the mutable columns.
module SleeperSync
  # Sleeper regenerates the player dictionary once a day; anything more often
  # is wasted bandwidth on a multi-megabyte payload.
  PLAYER_STALE_AFTER = 24.hours

  def self.client
    @client ||= Sleeper::Client.new
  end

  # Lets tests (and the console) swap in a stubbed client.
  def self.client=(client)
    @client = client
  end

  # The undocumented projections API, kept on its own client.
  def self.projections_client
    @projections_client ||= Sleeper::Projections.new
  end

  def self.projections_client=(client)
    @projections_client = client
  end

  # The undocumented roster% / start% API, on a third host again.
  def self.research_client
    @research_client ||= Sleeper::Research.new
  end

  def self.research_client=(client)
    @research_client = client
  end

  # The GraphQL endpoint, which is where per-league player state lives.
  def self.graph_client
    @graph_client ||= Sleeper::Graph.new
  end

  def self.graph_client=(client)
    @graph_client = client
  end
end

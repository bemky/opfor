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
end

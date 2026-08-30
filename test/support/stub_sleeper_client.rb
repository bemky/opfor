# A hand-rolled stand-in for Sleeper::Client with the same method surface,
# returning payloads shaped like the real API's.
class StubSleeperClient
  attr_accessor :user_payload, :leagues_payload, :league_payloads, :users_payload,
                :rosters_payload, :players_payload, :trending_payload, :state_payload
  attr_reader :calls

  def initialize
    @user_payload = nil
    @leagues_payload = []
    @league_payloads = {}
    @users_payload = []
    @rosters_payload = []
    @players_payload = {}
    @trending_payload = []
    @state_payload = { "season" => "2025", "week" => 4 }
    @calls = []
  end

  def user(username_or_id)
    record(:user, username_or_id)
    user_payload
  end

  def leagues_for_user(user_id, season:, sport: "nfl")
    record(:leagues_for_user, user_id, season, sport)
    leagues_payload
  end

  def league(league_id)
    record(:league, league_id)
    league_payloads[league_id] || leagues_payload.find { |l| l["league_id"] == league_id }
  end

  def league_users(league_id)
    record(:league_users, league_id)
    users_payload
  end

  def league_rosters(league_id)
    record(:league_rosters, league_id)
    rosters_payload
  end

  def league_transactions(league_id, round)
    record(:league_transactions, league_id, round)
    []
  end

  def league_matchups(league_id, week)
    record(:league_matchups, league_id, week)
    []
  end

  def state(sport = "nfl")
    record(:state, sport)
    state_payload
  end

  def players(sport = "nfl")
    record(:players, sport)
    players_payload
  end

  def trending_players(type: "add", sport: "nfl", lookback_hours: 24, limit: 25)
    record(:trending_players, type, lookback_hours, limit)
    trending_payload
  end

  def called?(method_name)
    calls.any? { |call| call.first == method_name }
  end

  def call_count(method_name)
    calls.count { |call| call.first == method_name }
  end

  private

  def record(*args)
    @calls << args
  end
end

require "test_helper"

module Sleeper
  # Records the URIs it is asked for and replays canned bodies, so these tests
  # never touch the network.
  class FakeTransport
    attr_reader :requests

    def initialize(responses = {})
      @responses = responses
      @requests = []
    end

    def get(uri)
      @requests << uri.to_s
      key = @responses.keys.find { |k| uri.to_s.include?(k) }
      raise NotFoundError.new(status: 404, url: uri.to_s) if key.nil?

      value = @responses[key]
      value.is_a?(Proc) ? value.call(uri) : value
    end
  end

  class ClientTest < ActiveSupport::TestCase
    test "user returns the parsed body" do
      client = Client.new(transport: FakeTransport.new(
        "user/benehmke" => '{"user_id":"123","username":"benehmke"}'
      ))

      assert_equal "123", client.user("benehmke")["user_id"]
      assert_equal "https://api.sleeper.app/v1/user/benehmke", client.transport.requests.first
    end

    test "user returns nil when Sleeper 404s" do
      client = Client.new(transport: FakeTransport.new)

      assert_nil client.user("nobody")
    end

    test "user returns nil for the literal null body Sleeper sends for unknown names" do
      client = Client.new(transport: FakeTransport.new("user/nobody" => "null"))

      assert_nil client.user("nobody")
    end

    test "leagues_for_user builds the sport and season path" do
      client = Client.new(transport: FakeTransport.new(
        "leagues/nfl/2025" => '[{"league_id":"999"}]'
      ))

      leagues = client.leagues_for_user("123", season: 2025)

      assert_equal [ "999" ], leagues.map { |l| l["league_id"] }
      assert_equal "https://api.sleeper.app/v1/user/123/leagues/nfl/2025",
                   client.transport.requests.first
    end

    test "collection endpoints return an empty collection instead of nil" do
      client = Client.new(transport: FakeTransport.new)

      assert_equal [], client.leagues_for_user("123", season: 2025)
      assert_equal [], client.league_users("999")
      assert_equal [], client.league_rosters("999")
      assert_equal [], client.league_transactions("999", 3)
      assert_equal({}, client.players)
    end

    test "trending_players passes lookback and limit as query params" do
      client = Client.new(transport: FakeTransport.new(
        "trending/add" => '[{"player_id":"4046","count":900}]'
      ))

      trending = client.trending_players(lookback_hours: 48, limit: 5)

      assert_equal "4046", trending.first["player_id"]
      assert_includes client.transport.requests.first, "lookback_hours=48"
      assert_includes client.transport.requests.first, "limit=5"
    end

    test "path segments are escaped" do
      client = Client.new(transport: FakeTransport.new("user/" => "null"))

      client.user("a b/c")

      assert_equal "https://api.sleeper.app/v1/user/a%20b%2Fc", client.transport.requests.first
    end

    test "a non-JSON body raises ParseError" do
      client = Client.new(transport: FakeTransport.new("league/999" => "<html>oops</html>"))

      assert_raises(ParseError) { client.league("999") }
    end
  end
end

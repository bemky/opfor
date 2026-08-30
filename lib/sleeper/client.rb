require "erb"
require "json"
require "uri"

module Sleeper
  # One method per Sleeper endpoint. Every method returns parsed JSON
  # (Hash/Array) or nil when Sleeper reports the resource does not exist --
  # note that Sleeper answers unknown usernames with a 200 and a literal
  # `null` body rather than a 404, so both shapes collapse to nil here.
  class Client
    BASE_URL = "https://api.sleeper.app/v1".freeze
    DEFAULT_SPORT = "nfl".freeze

    attr_reader :transport

    # +transport+ is anything responding to #get(uri) and returning the
    # response body. Injectable so tests never touch the network.
    def initialize(transport: HttpTransport.new)
      @transport = transport
    end

    # https://api.sleeper.app/v1/user/<username or user_id>
    def user(username_or_id)
      get("user/#{escape(username_or_id)}")
    end

    # Every league the user belongs to in a given season.
    def leagues_for_user(user_id, season:, sport: DEFAULT_SPORT)
      get("user/#{escape(user_id)}/leagues/#{escape(sport)}/#{escape(season)}") || []
    end

    def league(league_id)
      get("league/#{escape(league_id)}")
    end

    # The people in the league. `metadata.team_name` holds the team name when
    # the manager has set one; otherwise fall back to their display_name.
    def league_users(league_id)
      get("league/#{escape(league_id)}/users") || []
    end

    # The rosters. `settings.waiver_budget_used` is the FAAB already spent.
    def league_rosters(league_id)
      get("league/#{escape(league_id)}/rosters") || []
    end

    # Transactions for one week ("round"). FAAB bids show up as
    # `settings.waiver_bid` on waiver-type transactions.
    def league_transactions(league_id, round)
      get("league/#{escape(league_id)}/transactions/#{escape(round)}") || []
    end

    def league_matchups(league_id, week)
      get("league/#{escape(league_id)}/matchups/#{escape(week)}") || []
    end

    # Current season/week as Sleeper sees it.
    def state(sport = DEFAULT_SPORT)
      get("state/#{escape(sport)}")
    end

    # The full player dictionary keyed by player_id. Multiple megabytes --
    # fetch at most once a day and cache the result locally.
    def players(sport = DEFAULT_SPORT)
      get("players/#{escape(sport)}") || {}
    end

    # type is "add" or "drop". Returns [{"player_id" =>, "count" =>}, ...]
    def trending_players(type: "add", sport: DEFAULT_SPORT, lookback_hours: 24, limit: 25)
      get("players/#{escape(sport)}/trending/#{escape(type)}",
          lookback_hours: lookback_hours, limit: limit) || []
    end

    private

    def get(path, **query)
      uri = URI.parse("#{BASE_URL}/#{path}")
      uri.query = URI.encode_www_form(query) if query.any?

      body = transport.get(uri)
      parse(body, uri)
    rescue NotFoundError
      nil
    end

    def parse(body, uri)
      return nil if body.nil? || body.strip.empty?

      JSON.parse(body)
    rescue JSON::ParserError => e
      raise ParseError, "Could not parse Sleeper response from #{uri}: #{e.message}"
    end

    def escape(segment)
      ERB::Util.url_encode(segment.to_s)
    end
  end
end

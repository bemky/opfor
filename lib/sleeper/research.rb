require "erb"
require "json"
require "uri"

module Sleeper
  # Sleeper's "research" data: what percentage of leagues roster a player, and
  # what percentage start him. This is the ownership number the Sleeper app
  # shows as ROSTER % / START %, and it is the only demand signal available
  # *before* a waiver run rather than after it.
  #
  # Undocumented, like Sleeper::Projections, and on a third host again
  # (api.sleeper.com, though api.sleeper.app answers identically).
  #
  #   GET /players/nfl/research/regular/2026/1?league_type=3
  #   => { "11533" => { "owned" => 99.3, "started" => 98.2 }, ... }
  #
  # For the current season only weeks up to the current one return data;
  # future weeks come back null. Past seasons carry the full weekly history,
  # which is what makes backtesting a bid model possible.
  class Research
    BASE_URL = "https://api.sleeper.com".freeze
    DEFAULT_SPORT = "nfl".freeze

    attr_reader :transport

    def initialize(transport: HttpTransport.new)
      @transport = transport
    end

    # +league_type+ is the league's own settings["type"], passed through the
    # way the Sleeper app passes it. In practice only type 2 (dynasty) returns
    # a different cohort -- everything else answers with the same default set
    # -- but mirroring the app keeps us right if that ever changes.
    #
    # Returns {} rather than nil for a week Sleeper has no data for.
    def ownership(season:, week: nil, league_type: nil, season_type: "regular", sport: DEFAULT_SPORT)
      path = "players/#{escape(sport)}/research/#{escape(season_type)}/#{escape(season)}"
      path += "/#{escape(week)}" if week.present?

      payload = get(path, league_type: league_type)
      payload.is_a?(Hash) ? payload : {}
    end

    private

    def get(path, league_type: nil)
      uri = URI.parse("#{BASE_URL}/#{path}")
      uri.query = URI.encode_www_form(league_type: league_type) if league_type.present?

      parse(transport.get(uri), uri)
    rescue NotFoundError
      nil
    end

    def parse(body, uri)
      return nil if body.nil? || body.strip.empty?

      JSON.parse(body)
    rescue JSON::ParserError => e
      raise ParseError, "Could not parse Sleeper research from #{uri}: #{e.message}"
    end

    def escape(segment)
      ERB::Util.url_encode(segment.to_s)
    end
  end
end

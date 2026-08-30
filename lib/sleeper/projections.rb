require "erb"
require "json"
require "uri"

module Sleeper
  # Projections and stats live on endpoints Sleeper does not document: no
  # /v1 prefix, no stability guarantee, and unknown query params are silently
  # ignored rather than rejected. Kept apart from Sleeper::Client so a
  # breaking change upstream is contained to this file.
  #
  # Nothing here is league-aware -- Sleeper has no league-scored projection
  # endpoint (a league_id param is accepted and ignored). Scoring is applied
  # locally by LeagueScoring, using the raw stat line each row carries.
  class Projections
    BASE_URL = "https://api.sleeper.app".freeze
    DEFAULT_SPORT = "nfl".freeze
    DEFAULT_POSITIONS = %w[QB RB WR TE K DEF].freeze

    attr_reader :transport

    def initialize(transport: nil)
      # Weekly payloads run a couple of megabytes; give them room.
      @transport = transport || HttpTransport.new(read_timeout: 90)
    end

    # One week of projections. Rows carry a `stats` hash, an embedded
    # `player`, and Sleeper's own pts_ppr/pts_half_ppr/pts_std.
    def week(season:, week:, positions: DEFAULT_POSITIONS, season_type: "regular", sport: DEFAULT_SPORT)
      get("projections/#{escape(sport)}/#{escape(season)}/#{escape(week)}",
          positions: positions, season_type: season_type)
    end

    # Full-season projections. Same shape, with a null week and gp near 18.
    def season(season:, positions: DEFAULT_POSITIONS, season_type: "regular", sport: DEFAULT_SPORT)
      get("projections/#{escape(sport)}/#{escape(season)}",
          positions: positions, season_type: season_type)
    end

    # Actual results, for backtesting the bid model.
    def week_stats(season:, week:, positions: DEFAULT_POSITIONS, season_type: "regular", sport: DEFAULT_SPORT)
      get("stats/#{escape(sport)}/#{escape(season)}/#{escape(week)}",
          positions: positions, season_type: season_type)
    end

    private

    def get(path, positions:, season_type:)
      uri = URI.parse("#{BASE_URL}/#{path}")
      uri.query = URI.encode_www_form(query_pairs(positions, season_type))

      body = transport.get(uri)
      parsed = parse(body, uri)
      parsed.is_a?(Array) ? parsed : []
    rescue NotFoundError
      []
    end

    # Sleeper wants one repeated position[] pair per position.
    def query_pairs(positions, season_type)
      pairs = [ [ "season_type", season_type ], [ "order_by", "pts_ppr" ] ]
      Array(positions).each { |position| pairs << [ "position[]", position ] }
      pairs
    end

    def parse(body, uri)
      return nil if body.nil? || body.strip.empty?

      JSON.parse(body)
    rescue JSON::ParserError => e
      raise ParseError, "Could not parse Sleeper projections from #{uri}: #{e.message}"
    end

    def escape(segment)
      ERB::Util.url_encode(segment.to_s)
    end
  end
end

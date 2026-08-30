require "json"
require "uri"

module Sleeper
  # Sleeper's GraphQL endpoint -- a fourth API surface, after the documented
  # REST client, the projections host and the research host. Undocumented and
  # unauthenticated, and the only place that exposes per-league player state:
  # in particular waiver_clears_at, which is what separates a player sitting
  # on waivers (sealed FAAB bid) from a plain free agent (first come, free).
  #
  # Only players with some league-specific state come back, so the payload is
  # a couple of dozen rows even for an 18-team league.
  class Graph
    ENDPOINT = "https://sleeper.app/graphql".freeze

    LEAGUE_PLAYERS_QUERY = <<~GRAPHQL.freeze
      query league_players($league_id: Snowflake!) {
        league_players(league_id: $league_id) {
          player_id
          league_id
          settings
          metadata
        }
      }
    GRAPHQL

    attr_reader :transport

    def initialize(transport: HttpTransport.new)
      @transport = transport
    end

    # => [{ "player_id" => "8161", "settings" => { "waiver_clears_at" => 1788267970 } }, ...]
    def league_players(league_id)
      data = query(LEAGUE_PLAYERS_QUERY, league_id: league_id.to_s)
      Array(data&.dig("league_players"))
    end

    private

    def query(document, **variables)
      uri = URI.parse(ENDPOINT)
      body = JSON.generate(query: document, variables: variables)

      payload = parse(transport.post(uri, body), uri)
      return nil if payload.nil?

      if payload["errors"].present?
        raise Error, "Sleeper GraphQL error: #{payload["errors"].map { |e| e["message"] }.join('; ')}"
      end

      payload["data"]
    end

    def parse(body, uri)
      return nil if body.nil? || body.strip.empty?

      JSON.parse(body)
    rescue JSON::ParserError => e
      raise ParseError, "Could not parse Sleeper GraphQL response from #{uri}: #{e.message}"
    end
  end
end

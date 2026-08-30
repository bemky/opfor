# Client for the public, read-only Sleeper API: https://docs.sleeper.com/
#
# Sleeper requires no authentication and asks callers to stay under roughly
# 1000 calls per minute per IP. The heavy endpoint is the player dictionary
# (several megabytes); it is meant to be fetched at most once a day.
module Sleeper
  # Base class for every failure raised out of the client.
  class Error < StandardError; end

  # The API answered, but with a status we cannot use.
  class ResponseError < Error
    attr_reader :status, :url, :body

    def initialize(status:, url:, body: nil)
      @status = status
      @url = url
      @body = body
      super("Sleeper API returned #{status} for #{url}")
    end
  end

  class NotFoundError < ResponseError; end
  class RateLimitedError < ResponseError; end
  class ServerError < ResponseError; end

  # The request never completed (timeout, DNS failure, connection reset).
  class ConnectionError < Error; end

  # The body came back but was not the JSON we expected.
  class ParseError < Error; end

  def self.client
    @client ||= Client.new
  end
end

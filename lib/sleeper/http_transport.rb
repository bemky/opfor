require "net/http"
require "openssl"

module Sleeper
  # Net::HTTP transport with modest retries. Sleeper is a public API with no
  # auth, so the only interesting failures are timeouts, 429s and 5xxs.
  class HttpTransport
    USER_AGENT = "opfor".freeze

    attr_reader :open_timeout, :read_timeout, :max_attempts

    def initialize(open_timeout: 5, read_timeout: 30, max_attempts: 3, backoff: 0.5)
      @open_timeout = open_timeout
      @read_timeout = read_timeout
      @max_attempts = max_attempts
      @backoff = backoff
    end

    # Returns the response body as a String, or raises a Sleeper::Error.
    def get(uri)
      with_retries { perform(uri) }
    end

    # For Sleeper's GraphQL endpoint, which is the only surface that needs a
    # body. +json+ is sent as-is.
    def post(uri, json)
      with_retries { perform(uri, body: json) }
    end

    private

    def with_retries
      attempt = 0

      begin
        attempt += 1
        yield
      rescue RateLimitedError, ServerError, ConnectionError => e
        raise e if attempt >= max_attempts

        sleep(@backoff * (2**(attempt - 1)))
        retry
      end
    end

    def perform(uri, body: nil)
      request = if body
                  Net::HTTP::Post.new(uri).tap do |post|
                    post["Content-Type"] = "application/json"
                    post.body = body
                  end
      else
                  Net::HTTP::Get.new(uri)
      end
      request["Accept"] = "application/json"
      request["User-Agent"] = USER_AGENT

      response = Net::HTTP.start(uri.host, uri.port,
                                 use_ssl: uri.scheme == "https",
                                 open_timeout: open_timeout,
                                 read_timeout: read_timeout) do |http|
        http.request(request)
      end

      handle(response, uri)
    rescue Timeout::Error, SystemCallError, IOError, OpenSSL::SSL::SSLError => e
      raise ConnectionError, "#{e.class}: #{e.message} (#{uri})"
    end

    def handle(response, uri)
      case response
      when Net::HTTPSuccess    then response.body
      when Net::HTTPNotFound   then raise NotFoundError.new(status: 404, url: uri.to_s, body: response.body)
      when Net::HTTPTooManyRequests
        raise RateLimitedError.new(status: 429, url: uri.to_s, body: response.body)
      when Net::HTTPServerError
        raise ServerError.new(status: response.code.to_i, url: uri.to_s, body: response.body)
      else
        raise ResponseError.new(status: response.code.to_i, url: uri.to_s, body: response.body)
      end
    end
  end
end

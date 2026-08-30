require "net/http"
require "openssl"
require "uri"

module Gemini
  # Net::HTTP POST with the API key header and modest retries.
  class HttpTransport
    attr_reader :open_timeout, :read_timeout, :max_attempts

    def initialize(open_timeout: 5, read_timeout: 120, max_attempts: 3, backoff: 1.0)
      @open_timeout = open_timeout
      @read_timeout = read_timeout
      @max_attempts = max_attempts
      @backoff = backoff
    end

    # Returns [status_integer, body_string].
    def post(uri, body, api_key)
      attempt = 0

      begin
        attempt += 1
        perform(uri, body, api_key)
      rescue ConnectionError => e
        raise e if attempt >= max_attempts

        sleep(@backoff * (2**(attempt - 1)))
        retry
      end
    end

    private

    def perform(uri, body, api_key)
      request = Net::HTTP::Post.new(uri)
      request["Content-Type"] = "application/json"
      request["x-goog-api-key"] = api_key
      request.body = body

      response = Net::HTTP.start(uri.host, uri.port,
                                 use_ssl: true,
                                 open_timeout: open_timeout,
                                 read_timeout: read_timeout) do |http|
        http.request(request)
      end

      [ response.code.to_i, response.body ]
    rescue Timeout::Error, SystemCallError, IOError, OpenSSL::SSL::SSLError => e
      raise ConnectionError, "#{e.class}: #{e.message} (#{uri})"
    end
  end
end

# Client for Google's Gemini API (generativelanguage.googleapis.com).
#
# Interface-compatible with Claude::Cli: both expose
# #complete(prompt:, system:, schema:) and return something answering #text,
# #model and #cost_usd, so Waivers::Predictor does not care which is wired up.
module Gemini
  class Error < StandardError; end

  # No API key in credentials, or an empty one.
  class ConfigurationError < Error; end

  class ResponseError < Error
    attr_reader :status, :body

    def initialize(status:, message:, body: nil)
      @status = status
      @body = body
      super("Gemini API returned #{status}: #{message}")
    end
  end

  # The project has not enabled generativelanguage.googleapis.com, or the key
  # is restricted away from it. Distinct from a plain 403 because the fix is
  # a console click rather than a code change.
  class ServiceDisabledError < ResponseError; end

  class ConnectionError < Error; end
  class ParseError < Error; end

  # Mirrors Claude::Response.
  Response = Struct.new(:text, :model, :cost_usd, :duration_ms, :usage, :raw,
                        keyword_init: true)
end

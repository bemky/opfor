require "json"
require "uri"

module Gemini
  # One-shot completions against generateContent.
  #
  #   Gemini::Client.new.complete(prompt: "...", system: "...", schema: {...})
  #
  # Passing a +schema+ turns on Gemini's structured output, so the model is
  # constrained to emit conforming JSON rather than merely asked to. That is
  # the main reason to prefer this over shelling out to a CLI: the fenced-
  # code-block tolerance downstream becomes a belt-and-braces measure rather
  # than the first line of defence.
  class Client
    BASE_URL = "https://generativelanguage.googleapis.com/v1beta".freeze
    DEFAULT_MODEL = "gemini-3.5-flash-lite".freeze

    # List prices in USD per million tokens, used only to estimate what a run
    # cost for display. Not a billed figure -- update when pricing moves, and
    # expect nil for a model that is not listed, which is deliberately the
    # case for the current default: guessing at a price would be worse than
    # reporting none. Add an entry once its real pricing is known.
    ESTIMATED_PRICES_USD_PER_MILLION = {
      "gemini-2.5-flash" => { input: 0.30, output: 2.50 },
      "gemini-2.5-flash-lite" => { input: 0.10, output: 0.40 },
      "gemini-2.5-pro" => { input: 1.25, output: 10.00 },
      "gemini-2.0-flash" => { input: 0.10, output: 0.40 }
    }.freeze

    attr_reader :model, :transport, :temperature

    def initialize(api_key: nil, model: DEFAULT_MODEL, transport: HttpTransport.new, temperature: 1.0)
      @api_key = api_key
      @model = model
      @transport = transport
      @temperature = temperature
    end

    def api_key
      @api_key ||= Rails.application.credentials.dig(:gemini, :api_key)
      raise ConfigurationError, "No gemini.api_key in Rails credentials" if @api_key.blank?

      @api_key
    end

    def complete(prompt:, system: nil, schema: nil)
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      status, body = transport.post(endpoint, request_body(prompt, system, schema), api_key)
      payload = parse(body)

      raise_for_status(status, payload) unless status == 200

      Response.new(
        text: extract_text(payload),
        model: model,
        cost_usd: estimated_cost(payload["usageMetadata"]),
        duration_ms: ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000).round,
        usage: payload["usageMetadata"],
        raw: payload
      )
    end

    private

    def endpoint
      URI.parse("#{BASE_URL}/models/#{model}:generateContent")
    end

    def request_body(prompt, system, schema)
      config = { temperature: temperature }
      if schema
        config[:responseMimeType] = "application/json"
        config[:responseSchema] = schema
      end

      body = {
        contents: [ { role: "user", parts: [ { text: prompt } ] } ],
        generationConfig: config
      }
      body[:systemInstruction] = { parts: [ { text: system } ] } if system.present?

      JSON.generate(body)
    end

    def parse(body)
      return {} if body.blank?

      JSON.parse(body)
    rescue JSON::ParserError => e
      raise ParseError, "Could not parse Gemini response: #{e.message}"
    end

    def raise_for_status(status, payload)
      message = payload.dig("error", "message").to_s
      disabled = Array(payload.dig("error", "details"))
                 .any? { |detail| detail["reason"] == "SERVICE_DISABLED" }

      raise ServiceDisabledError.new(status: status, message: message, body: payload) if disabled

      raise ResponseError.new(status: status, message: message, body: payload)
    end

    def extract_text(payload)
      candidate = payload.dig("candidates", 0)

      # A safety block or a token ceiling comes back as a candidate with no
      # parts, which is far more confusing downstream than an explicit raise.
      if candidate.nil? || candidate.dig("content", "parts").blank?
        reason = candidate&.dig("finishReason") || payload.dig("promptFeedback", "blockReason") || "no candidates"
        raise ResponseError.new(status: 200, message: "Gemini returned no content (#{reason})", body: payload)
      end

      candidate["content"]["parts"].filter_map { |part| part["text"] }.join
    end

    def estimated_cost(usage)
      prices = ESTIMATED_PRICES_USD_PER_MILLION[model]
      return nil if usage.blank? || prices.nil?

      input = usage["promptTokenCount"].to_i
      # Thinking tokens are billed as output but reported separately.
      output = usage["candidatesTokenCount"].to_i + usage["thoughtsTokenCount"].to_i

      (((input * prices[:input]) + (output * prices[:output])) / 1_000_000.0).round(6)
    end
  end
end

require "test_helper"

module Gemini
  # Records requests and replays canned responses, so nothing here touches
  # the network or spends a token.
  class FakeTransport
    attr_reader :requests
    attr_accessor :status, :body

    def initialize(status: 200, body: nil)
      @status = status
      @body = body
      @requests = []
    end

    def post(uri, body, api_key)
      @requests << { uri: uri.to_s, body: JSON.parse(body), api_key: api_key }
      [ status, @body ]
    end

    def last_body = requests.last[:body]
  end

  class ClientTest < ActiveSupport::TestCase
    def ok_response(text: '[{"add_player_id":"1"}]', prompt_tokens: 1000, output_tokens: 200, thoughts: 0)
      JSON.generate(
        "candidates" => [ { "content" => { "parts" => [ { "text" => text } ], "role" => "model" },
                            "finishReason" => "STOP" } ],
        "usageMetadata" => { "promptTokenCount" => prompt_tokens,
                             "candidatesTokenCount" => output_tokens,
                             "thoughtsTokenCount" => thoughts }
      )
    end

    def client(transport, **options)
      Client.new(api_key: "test-key", transport: transport, **options)
    end

    test "returns the candidate text" do
      transport = FakeTransport.new(body: ok_response(text: '[{"a":1}]'))

      response = client(transport).complete(prompt: "hello")

      assert_equal '[{"a":1}]', response.text
      assert_equal Client::DEFAULT_MODEL, response.model
    end

    test "sends the prompt, system instruction and key" do
      transport = FakeTransport.new(body: ok_response)

      client(transport).complete(prompt: "the situation", system: "be terse")

      assert_equal "test-key", transport.requests.last[:api_key]
      assert_includes transport.requests.last[:uri], "#{Client::DEFAULT_MODEL}:generateContent"
      assert_equal "the situation", transport.last_body.dig("contents", 0, "parts", 0, "text")
      assert_equal "be terse", transport.last_body.dig("systemInstruction", "parts", 0, "text")
    end

    test "omits the system instruction when there is none" do
      transport = FakeTransport.new(body: ok_response)

      client(transport).complete(prompt: "hello")

      assert_not transport.last_body.key?("systemInstruction")
    end

    test "a schema turns on structured output" do
      transport = FakeTransport.new(body: ok_response)

      client(transport).complete(prompt: "hello", schema: Waivers::Prompt::RESPONSE_SCHEMA)

      config = transport.last_body["generationConfig"]
      assert_equal "application/json", config["responseMimeType"]
      assert_equal "ARRAY", config.dig("responseSchema", "type")
      assert_includes config.dig("responseSchema", "items", "required"), "add_player_id"
    end

    test "no schema leaves response mime type unset" do
      transport = FakeTransport.new(body: ok_response)

      client(transport).complete(prompt: "hello")

      assert_not transport.last_body["generationConfig"].key?("responseMimeType")
    end

    test "estimates cost from token usage" do
      transport = FakeTransport.new(body: ok_response(prompt_tokens: 1_000_000, output_tokens: 1_000_000))

      response = client(transport, model: "gemini-2.5-flash").complete(prompt: "hello")

      # 0.30 in + 2.50 out per million.
      assert_in_delta 2.80, response.cost_usd, 0.0001
    end

    test "thinking tokens are billed as output" do
      transport = FakeTransport.new(body: ok_response(prompt_tokens: 0, output_tokens: 0, thoughts: 1_000_000))

      response = client(transport, model: "gemini-2.5-flash").complete(prompt: "hello")

      assert_in_delta 2.50, response.cost_usd, 0.0001
    end

    test "an unpriced model reports no cost rather than a wrong one" do
      transport = FakeTransport.new(body: ok_response)

      response = client(transport, model: "gemini-9-experimental").complete(prompt: "hello")

      assert_nil response.cost_usd
    end

    test "the current default is unpriced, so runs report no cost until a price is added" do
      transport = FakeTransport.new(body: ok_response)

      assert_nil client(transport).complete(prompt: "hello").cost_usd
      assert_not Client::ESTIMATED_PRICES_USD_PER_MILLION.key?(Client::DEFAULT_MODEL)
    end

    test "a disabled API raises a distinct error" do
      transport = FakeTransport.new(status: 403, body: JSON.generate(
        "error" => { "code" => 403, "message" => "Gemini API has not been used in project 1 before",
                     "details" => [ { "reason" => "SERVICE_DISABLED" } ] }
      ))

      error = assert_raises(ServiceDisabledError) { client(transport).complete(prompt: "hello") }
      assert_equal 403, error.status
    end

    test "other error statuses raise ResponseError" do
      transport = FakeTransport.new(status: 429, body: JSON.generate(
        "error" => { "code" => 429, "message" => "Quota exceeded" }
      ))

      error = assert_raises(ResponseError) { client(transport).complete(prompt: "hello") }
      assert_match "Quota exceeded", error.message
      assert_not_kind_of ServiceDisabledError, error
    end

    test "a blocked or truncated answer raises rather than returning empty text" do
      transport = FakeTransport.new(body: JSON.generate(
        "candidates" => [ { "finishReason" => "MAX_TOKENS", "content" => { "parts" => [] } } ]
      ))

      error = assert_raises(ResponseError) { client(transport).complete(prompt: "hello") }
      assert_match "MAX_TOKENS", error.message
    end

    test "unparseable JSON raises ParseError" do
      transport = FakeTransport.new(body: "<html>gateway error</html>")

      assert_raises(ParseError) { client(transport).complete(prompt: "hello") }
    end

    test "a missing API key is a configuration error" do
      transport = FakeTransport.new(body: ok_response)

      assert_raises(ConfigurationError) do
        Client.new(api_key: "", transport: transport).complete(prompt: "hello")
      end
    end

    test "every error is a Gemini::Error, so one rescue covers the family" do
      assert_operator ServiceDisabledError, :<, Error
      assert_operator ResponseError, :<, Error
      assert_operator ParseError, :<, Error
      assert_operator ConnectionError, :<, Error
      assert_operator ConfigurationError, :<, Error
    end
  end
end

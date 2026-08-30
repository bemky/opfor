# Stand-in for whichever model client is wired up (Gemini::Client,
# Claude::Cli). Hands back canned text without a network call.
class StubLlmClient
  attr_accessor :text, :error
  attr_reader :prompts

  def initialize(text = "[]")
    @text = text
    @error = nil
    @prompts = []
  end

  def complete(prompt:, system: nil, schema: nil)
    @prompts << { prompt: prompt, system: system, schema: schema }
    raise @error if @error

    body = @text.is_a?(Proc) ? @text.call(prompt) : @text
    Gemini::Response.new(text: body, model: "stub", cost_usd: 0.01, duration_ms: 1, raw: {},
                         usage: { "promptTokenCount" => 1_000, "candidatesTokenCount" => 100 })
  end

  def last_prompt = prompts.last&.fetch(:prompt)
  def last_schema = prompts.last&.fetch(:schema)
end

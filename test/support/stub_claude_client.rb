# Stand-in for Claude::Cli. Hands back canned text without shelling out.
class StubClaudeClient
  attr_accessor :text, :error
  attr_reader :prompts

  def initialize(text = "[]")
    @text = text
    @error = nil
    @prompts = []
  end

  def complete(prompt:, system: nil)
    @prompts << { prompt: prompt, system: system }
    raise @error if @error

    body = @text.is_a?(Proc) ? @text.call(prompt) : @text
    Claude::Response.new(text: body, model: "stub", cost_usd: 0.01, duration_ms: 1, raw: {})
  end

  def last_prompt
    prompts.last&.fetch(:prompt)
  end
end

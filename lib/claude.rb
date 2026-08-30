# Adapters for asking Claude a question and getting text back.
#
# Two implementations are anticipated: Claude::Cli shells out to the Claude
# Code binary and needs no API key, and an HTTP adapter against the Anthropic
# API would slot in behind the same #complete signature. Callers depend only
# on that method, so swapping is a one-line change.
module Claude
  class Error < StandardError; end
  class TimeoutError < Error; end
  class InvocationError < Error; end

  # What every adapter returns.
  Response = Struct.new(:text, :model, :cost_usd, :duration_ms, :raw, keyword_init: true)
end

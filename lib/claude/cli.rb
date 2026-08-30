require "json"
require "open3"

module Claude
  # Runs the Claude Code binary in print mode and returns its answer.
  #
  #   claude -p --output-format json --model sonnet
  #
  # The prompt goes in on stdin, which keeps it clear of argv length limits.
  # No API key needed -- it rides on whatever the local CLI is logged into.
  #
  # Worth knowing about the economics: every invocation re-sends Claude Code's
  # own system prompt and tool definitions, which measured around 28k tokens
  # of overhead on a trivial call. For a batch of one-shot JSON completions
  # that overhead dwarfs the actual prompt, so this is the right adapter for
  # getting the flow working and the wrong one for running it at volume.
  class Cli
    DEFAULT_MODEL = "sonnet".freeze
    DEFAULT_TIMEOUT = 180

    attr_reader :binary, :model, :timeout

    def initialize(binary: "claude", model: DEFAULT_MODEL, timeout: DEFAULT_TIMEOUT)
      @binary = binary
      @model = model
      @timeout = timeout
    end

    # +schema+ is accepted for interface parity with Gemini::Client and
    # ignored: the CLI has no structured-output mode, which is why the JSON
    # parsing downstream still tolerates fences and stray prose.
    def complete(prompt:, system: nil, schema: nil)
      stdout, stderr, status = run(prompt, system)

      unless status.success?
        raise InvocationError, "claude exited #{status.exitstatus}: #{stderr.to_s.strip.first(500)}"
      end

      envelope = parse(stdout)
      if envelope["is_error"]
        raise InvocationError, "claude reported an error: #{envelope["result"].to_s.first(500)}"
      end

      Response.new(
        text: envelope["result"].to_s,
        model: model,
        cost_usd: envelope["total_cost_usd"],
        duration_ms: envelope["duration_ms"],
        raw: envelope
      )
    end

    private

    def command(system)
      args = [ binary, "-p", "--output-format", "json", "--model", model, "--max-turns", "1" ]
      args += [ "--system-prompt", system ] if system.present?
      args
    end

    def run(prompt, system)
      Open3.popen3(*command(system)) do |stdin, stdout, stderr, wait_thread|
        stdin.write(prompt)
        stdin.close

        # Drain both pipes concurrently; a full stderr buffer would otherwise
        # deadlock a chatty run.
        out = Thread.new { stdout.read }
        err = Thread.new { stderr.read }
        # On timeout popen3 closes these pipes underneath the readers, which
        # is expected here rather than worth reporting.
        [ out, err ].each { |thread| thread.report_on_exception = false }

        unless wait_thread.join(timeout)
          Process.kill("TERM", wait_thread.pid)
          [ out, err ].each(&:kill)
          raise TimeoutError, "claude did not answer within #{timeout}s"
        end

        [ out.value, err.value, wait_thread.value ]
      end
    rescue Errno::ENOENT
      raise InvocationError, "claude binary not found (looked for #{binary.inspect})"
    end

    def parse(stdout)
      JSON.parse(stdout)
    rescue JSON::ParserError => e
      raise InvocationError, "could not parse claude output: #{e.message}"
    end
  end
end

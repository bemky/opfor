require "test_helper"

module Claude
  # Drives the adapter against a stub script standing in for the real binary,
  # so the shell-out path is exercised without spending a model call.
  class CliTest < ActiveSupport::TestCase
    setup do
      @dir = Dir.mktmpdir("claude-cli-test")
    end

    teardown { FileUtils.remove_entry(@dir) }

    # Writes an executable that echoes +stdout+ and exits +status+.
    def fake_binary(stdout, status: 0, stderr: "", sleep_for: nil)
      path = File.join(@dir, "claude")
      File.write(path, <<~SH)
        #!/usr/bin/env bash
        cat > /dev/null
        #{"sleep #{sleep_for}" if sleep_for}
        >&2 printf '%s' #{Shellwords.escape(stderr)}
        printf '%s' #{Shellwords.escape(stdout)}
        exit #{status}
      SH
      FileUtils.chmod(0o755, path)
      path
    end

    def envelope(result, is_error: false)
      JSON.generate("result" => result, "is_error" => is_error,
                    "total_cost_usd" => 0.03, "duration_ms" => 1234)
    end

    test "returns the result text and metadata" do
      cli = Cli.new(binary: fake_binary(envelope(%({"ok":true}))), model: "sonnet")

      response = cli.complete(prompt: "hello")

      assert_equal %({"ok":true}), response.text
      assert_equal "sonnet", response.model
      assert_in_delta 0.03, response.cost_usd, 0.0001
      assert_equal 1234, response.duration_ms
    end

    test "raises when the binary exits non-zero" do
      cli = Cli.new(binary: fake_binary("", status: 1, stderr: "bad flag"))

      error = assert_raises(InvocationError) { cli.complete(prompt: "hello") }
      assert_match "bad flag", error.message
    end

    test "raises when the envelope reports an error" do
      cli = Cli.new(binary: fake_binary(envelope("rate limited", is_error: true)))

      assert_raises(InvocationError) { cli.complete(prompt: "hello") }
    end

    test "raises on unparseable output" do
      cli = Cli.new(binary: fake_binary("not json at all"))

      assert_raises(InvocationError) { cli.complete(prompt: "hello") }
    end

    test "raises a clear error when the binary is missing" do
      cli = Cli.new(binary: File.join(@dir, "nope"))

      error = assert_raises(InvocationError) { cli.complete(prompt: "hello") }
      assert_match "not found", error.message
    end

    test "kills a run that overruns its timeout" do
      cli = Cli.new(binary: fake_binary(envelope("late"), sleep_for: 5), timeout: 1)

      assert_raises(TimeoutError) { cli.complete(prompt: "hello") }
    end
  end
end

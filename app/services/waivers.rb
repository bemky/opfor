# Predicting how each team will bid on the waiver wire.
module Waivers
  # The model answered, but not with something we can use.
  class PredictionError < StandardError; end

  # What one team's prediction may fail with without costing us the rest of
  # the league. Anything else aborts the run.
  def self.recoverable_errors
    [ PredictionError, Gemini::Error, Claude::Error ]
  end

  # The model behind the bid predictions. Gemini by default; Claude::Cli
  # implements the same #complete(prompt:, system:, schema:) and can be
  # swapped in without touching anything downstream -- useful as a fallback
  # while the Gemini project's API access is being sorted out.
  def self.client
    @client ||= Gemini::Client.new
  end

  def self.client=(client)
    @client = client
  end
end

# One team's slice of a prediction run: what it was asked, what it answered,
# and how that went.
#
# Each of these is predicted by its own job, so this row -- not the run -- is
# where status and results actually live. The run is a roll-up of them.
#
# The prompt is kept verbatim rather than regenerated: rebuilding it later
# would show today's rosters, projections and ownership rather than what the
# model was looking at when it answered.
class WaiverPredictionTeam < ApplicationRecord
  STATUSES = %w[pending running completed failed].freeze
  UNFINISHED = %w[pending running].freeze

  belongs_to :waiver_prediction_run
  belongs_to :roster

  validates :status, inclusion: { in: STATUSES }

  scope :pending, -> { where(status: "pending") }
  scope :running, -> { where(status: "running") }
  scope :unfinished, -> { where(status: UNFINISHED) }
  scope :completed, -> { where(status: "completed") }
  scope :failed, -> { where(status: "failed") }

  delegate :league, :week, to: :waiver_prediction_run

  def pending? = status == "pending"
  def running? = status == "running"
  def completed? = status == "completed"
  def failed? = status == "failed"
  def finished? = !UNFINISHED.include?(status)

  def claims
    waiver_prediction_run.waiver_claims.where(roster_id: roster_id).in_priority_order
  end

  # The structured situation, for display. Nil until the team has been asked.
  def situation
    context.presence
  end

  def total_tokens
    return nil if prompt_tokens.nil? && output_tokens.nil?

    prompt_tokens.to_i + output_tokens.to_i
  end

  def duration
    return nil if started_at.nil? || finished_at.nil?

    finished_at - started_at
  end

  def size_in_bytes
    user_prompt.to_s.bytesize + system_prompt.to_s.bytesize
  end

  def start!
    update!(status: "running", started_at: Time.current, error: nil, finished_at: nil)
  end

  def complete!(attributes)
    update!(attributes.merge(status: "completed", finished_at: Time.current))
  end

  def fail!(message)
    update!(status: "failed", error: message.to_s.first(1000), finished_at: Time.current)
  end
end

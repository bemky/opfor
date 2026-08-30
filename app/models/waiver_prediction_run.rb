# One pass of the bid model over a league's rosters.
#
# Claims hang off a run rather than off the league directly, so a run that
# crashed halfway or is still working can never be mistaken for the current
# picture -- the page reads the newest *finished* run.
class WaiverPredictionRun < ApplicationRecord
  # Jobs run in-process on the async adapter, so a server restart loses them
  # with the row still marked running. Past this, treat one as abandoned
  # rather than blocking every later attempt forever.
  STALE_AFTER = 30.minutes

  STATUSES = %w[running completed failed].freeze

  belongs_to :league
  has_many :waiver_claims, dependent: :delete_all
  has_many :waiver_prediction_contexts, dependent: :delete_all

  validates :week, presence: true
  validates :status, inclusion: { in: STATUSES }

  scope :for_week, ->(week) { where(week: week) }
  scope :running, -> { where(status: "running") }
  scope :finished, -> { where(status: %w[completed failed]) }
  scope :newest_first, -> { order(started_at: :desc) }

  def self.current_for(league, week)
    running.where(league: league, week: week).where(started_at: STALE_AFTER.ago..).first
  end

  def running? = status == "running"
  def completed? = status == "completed"
  def failed? = status == "failed"

  def stale?
    running? && started_at < STALE_AFTER.ago
  end

  def duration
    return nil if finished_at.nil?

    finished_at - started_at
  end

  def total_tokens
    return nil if prompt_tokens.nil? && output_tokens.nil?

    prompt_tokens.to_i + output_tokens.to_i
  end

  # We know what it consumed but have no price for the model, so any dollar
  # figure would be invented.
  def cost_unknown?
    cost_usd.nil? && total_tokens.present?
  end

  def complete!(attributes = {})
    update!(attributes.merge(status: "completed", finished_at: Time.current))
  end

  def fail!(message, attributes = {})
    update!(attributes.merge(status: "failed", error: message.to_s.first(1000),
                             finished_at: Time.current))
  end

  # A run where nothing was predicted is not a completion, whatever the
  # individual failures were.
  def finish!(attributes, error: nil)
    if attributes[:teams_predicted].to_i.zero? && attributes[:teams_failed].to_i.positive?
      fail!(error || "every team failed", attributes)
    else
      complete!(attributes.merge(error: error))
    end
  end
end

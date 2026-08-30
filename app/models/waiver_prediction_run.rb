# One pass of the bid model over a league's rosters.
#
# The work is done by one job per team; this row is the roll-up. Claims hang
# off it rather than off the league directly, so a run that is still working
# or that crashed halfway can never be mistaken for the current picture --
# the page reads the newest *finished* run.
class WaiverPredictionRun < ApplicationRecord
  # Jobs run in-process on the async adapter, so a server restart loses them
  # with the row still marked running. Past this, treat one as abandoned
  # rather than blocking every later attempt forever.
  STALE_AFTER = 30.minutes

  STATUSES = %w[running completed failed].freeze

  belongs_to :league
  has_many :waiver_claims, dependent: :delete_all
  has_many :waiver_prediction_teams, dependent: :delete_all
  has_many :rosters, through: :waiver_prediction_teams

  validates :week, presence: true
  validates :status, inclusion: { in: STATUSES }

  scope :for_week, ->(week) { where(week: week) }
  scope :running, -> { where(status: "running") }
  scope :finished, -> { where(status: %w[completed failed]) }
  scope :newest_first, -> { order(started_at: :desc) }

  def self.current_for(league, week)
    running.where(league: league, week: week).where(started_at: STALE_AFTER.ago..).first
  end

  # Opens a run, seeds a row per roster, and returns it. Enqueueing is the
  # caller's business: the rake task runs the teams inline, the button does
  # not.
  def self.open_for(league, week:)
    transaction do
      run = create!(league: league, week: week, started_at: Time.current,
                    teams_total: league.rosters.count)
      league.rosters.each { |roster| run.waiver_prediction_teams.create!(roster: roster) }
      run
    end
  end

  def running? = status == "running"
  def completed? = status == "completed"
  def failed? = status == "failed"

  def stale?
    running? && started_at < STALE_AFTER.ago
  end

  def finished_teams = waiver_prediction_teams.where.not(status: WaiverPredictionTeam::UNFINISHED)

  def progress
    [ finished_teams.count, waiver_prediction_teams.count ]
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

  # Closes the run once every team has finished. Locked, because the last two
  # teams can finish at the same moment and both believe they are last.
  def roll_up!
    with_lock do
      reload
      return self if !running? || waiver_prediction_teams.unfinished.exists?

      teams = waiver_prediction_teams.reload
      costs = teams.filter_map(&:cost_usd)
      tokens = teams.filter_map(&:total_tokens)
      reasons = teams.filter_map(&:error)

      finish!({ teams_total: teams.size,
                teams_predicted: teams.count(&:completed?),
                teams_failed: teams.count(&:failed?),
                claims_count: teams.sum(&:claims_count),
                cost_usd: (costs.sum if costs.any?),
                prompt_tokens: (teams.sum { |t| t.prompt_tokens.to_i } if tokens.any?),
                output_tokens: (teams.sum { |t| t.output_tokens.to_i } if tokens.any?),
                model: teams.filter_map(&:model).first },
              error: reasons.tally.max_by(&:last)&.first)
    end

    self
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

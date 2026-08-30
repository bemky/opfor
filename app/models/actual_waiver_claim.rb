# A waiver claim a manager really submitted, as Sleeper reports it once the
# waiver run has processed.
#
# The counterpart to WaiverClaim, which is what we *predicted* they would do.
# Sleeper returns losing claims alongside winning ones, so this table holds
# both -- a failed bid says as much about a manager's valuation as a
# successful one, and more about what it took to beat them.
class ActualWaiverClaim < ApplicationRecord
  # How well the prediction matched.
  EXACT = "exact".freeze           # right player and right drop
  PARTIAL = "partial".freeze       # right player, different drop
  UNPREDICTED = "unpredicted".freeze # we did not see this claim coming
  OUTCOMES = [ EXACT, PARTIAL, UNPREDICTED ].freeze

  WON = "complete".freeze
  LOST = "failed".freeze

  belongs_to :league
  belongs_to :roster
  belongs_to :add_player, class_name: "Player"
  belongs_to :drop_player, class_name: "Player", optional: true
  belongs_to :waiver_claim, optional: true

  validates :week, :amount, :status, presence: true
  validates :outcome, inclusion: { in: OUTCOMES }, allow_nil: true

  after_create :link_to_prediction

  scope :for_week, ->(week) { where(week: week) }
  scope :won, -> { where(status: WON) }
  scope :lost, -> { where(status: LOST) }
  scope :predicted, -> { where.not(waiver_claim_id: nil) }
  scope :unpredicted, -> { where(waiver_claim_id: nil) }
  scope :costliest_first, -> { order(amount: :desc) }

  def won? = status == WON
  def lost? = status == LOST

  # Ties an actual claim to what we predicted for the same team, week and
  # added player. The drop is what separates a full hit from a near miss:
  # getting the target right but the drop wrong means the read on the
  # manager's roster need was off even though the read on their target was
  # right.
  def link_to_prediction
    prediction = matching_prediction

    if prediction
      update!(waiver_claim: prediction,
              outcome: drop_player_id == prediction.drop_player_id ? EXACT : PARTIAL,
              outcome_ratio: deviation_from(prediction.amount))
    elsif predictions_exist_for_week?
      # We ran the model over this week and did not see this claim coming --
      # a real miss, as opposed to a week we simply never predicted.
      update!(outcome: UNPREDICTED)
    end
  end

  # Signed share by which the real bid exceeded what we predicted: predicted
  # $100 against an actual $110 gives 0.1, and $90 gives -0.1. Nil when there
  # is nothing to divide by, since a $0 prediction has no proportional error.
  def deviation_from(predicted_amount)
    return nil if predicted_amount.nil? || predicted_amount.zero?

    ((amount - predicted_amount) / predicted_amount.to_f).round(4)
  end

  def predicted_amount
    waiver_claim&.amount
  end

  private

  def predictions_exist_for_week?
    WaiverPredictionRun.finished.exists?(league_id: league_id, week: week)
  end

  # Newest finished run wins: an older run's guess is superseded.
  def matching_prediction
    WaiverClaim.joins(:waiver_prediction_run)
               .where(roster_id: roster_id, week: week, add_player_id: add_player_id)
               .where(waiver_prediction_runs: { status: %w[completed failed] })
               .order("waiver_prediction_runs.started_at DESC")
               .first
  end
end

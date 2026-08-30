# The prompt one team's prediction was actually built from.
#
# Stored rather than regenerated: a context rebuilt later reflects today's
# rosters, projections and ownership, not what the model was looking at when
# it answered. Without the verbatim copy there is no way to tell a bad model
# from a bad situation.
class WaiverPredictionContext < ApplicationRecord
  belongs_to :waiver_prediction_run
  belongs_to :roster

  validates :user_prompt, presence: true

  delegate :league, :week, to: :waiver_prediction_run

  # The structured situation, for display. Nil when nothing was recorded.
  def situation
    context.presence
  end

  def size_in_bytes
    user_prompt.to_s.bytesize + system_prompt.to_s.bytesize
  end
end

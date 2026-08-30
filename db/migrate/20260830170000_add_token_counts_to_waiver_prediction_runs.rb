class AddTokenCountsToWaiverPredictionRuns < ActiveRecord::Migration[8.1]
  def change
    # Tokens are reported by the API; dollars are our estimate from a price
    # table that will not always have an entry. Recording both means a run
    # can still say what it consumed when it cannot say what it cost.
    add_column :waiver_prediction_runs, :prompt_tokens, :integer
    add_column :waiver_prediction_runs, :output_tokens, :integer
  end
end

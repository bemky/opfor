class CreateWaiverPredictionTeams < ActiveRecord::Migration[8.1]
  # One row per team per run. Supersedes waiver_prediction_contexts, which
  # only held the prompt: now that each team is predicted by its own job, the
  # per-team row is also where its status, results and failure live. The run
  # becomes a roll-up of these rather than the thing that does the work.
  def change
    rename_table :waiver_prediction_contexts, :waiver_prediction_teams

    change_column_null :waiver_prediction_teams, :user_prompt, true

    change_table :waiver_prediction_teams, bulk: true do |t|
      t.string :status, null: false, default: "pending"
      t.integer :claims_count, null: false, default: 0
      t.decimal :cost_usd, precision: 8, scale: 4
      t.integer :prompt_tokens
      t.integer :output_tokens
      t.string :model
      t.text :error
      t.datetime :started_at
      t.datetime :finished_at
    end

    add_index :waiver_prediction_teams, [ :waiver_prediction_run_id, :status ],
              name: "index_prediction_teams_on_run_and_status"
  end
end

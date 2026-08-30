class CreateWaiverPredictionRuns < ActiveRecord::Migration[8.1]
  def change
    create_table :waiver_prediction_runs do |t|
      t.references :league, null: false, foreign_key: true
      t.integer :week, null: false
      t.string :status, null: false, default: "running"

      t.integer :teams_total, null: false, default: 0
      t.integer :teams_predicted, null: false, default: 0
      t.integer :teams_failed, null: false, default: 0
      t.integer :claims_count, null: false, default: 0
      t.decimal :cost_usd, precision: 8, scale: 4, default: 0
      t.string :model
      t.text :error

      t.datetime :started_at, null: false
      t.datetime :finished_at

      t.timestamps
    end

    add_index :waiver_prediction_runs, [ :league_id, :week, :started_at ]

    # Claims belong to the run that produced them, so a half-finished or
    # failed run can never be read as if it were the current picture.
    # Existing rows predate runs and are cheap to regenerate.
    up_only { execute("DELETE FROM waiver_claims") }
    add_reference :waiver_claims, :waiver_prediction_run, null: false, foreign_key: true

    remove_index :waiver_claims, column: [ :roster_id, :week, :priority ]
    add_index :waiver_claims, [ :waiver_prediction_run_id, :roster_id, :priority ],
              unique: true, name: "index_waiver_claims_on_run_roster_priority"
  end
end

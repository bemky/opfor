class CreateWaiverPredictionContexts < ActiveRecord::Migration[8.1]
  def change
    create_table :waiver_prediction_contexts do |t|
      t.references :waiver_prediction_run, null: false, foreign_key: true
      t.references :roster, null: false, foreign_key: true

      # Exactly what was sent, kept verbatim. Rebuilding it later would show
      # the situation as it is now rather than as the model saw it, which is
      # the opposite of what an audit trail is for.
      t.text :system_prompt
      t.text :user_prompt, null: false
      # The situation on its own, so displaying it does not mean scraping the
      # prompt for a JSON block -- the first brace in that text belongs to the
      # response schema, not the situation.
      t.json :context, default: {}, null: false

      t.timestamps
    end

    add_index :waiver_prediction_contexts, [ :waiver_prediction_run_id, :roster_id ],
              unique: true, name: "index_prediction_contexts_on_run_and_roster"
  end
end

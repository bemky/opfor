class CreateActualWaiverClaims < ActiveRecord::Migration[8.1]
  def change
    create_table :actual_waiver_claims do |t|
      t.references :league, null: false, foreign_key: true
      t.references :roster, null: false, foreign_key: true
      t.references :add_player, null: false, foreign_key: { to_table: :players }
      t.references :drop_player, foreign_key: { to_table: :players }

      t.integer :week, null: false
      t.integer :amount, null: false, default: 0
      # Sleeper returns losing claims as well as winning ones, which is the
      # more valuable half: a failed bid is the counterfactual.
      t.string :status, null: false
      # settings.seq -- the manager's own ordering across their claims.
      t.integer :sequence

      t.string :sleeper_transaction_id, null: false
      t.datetime :submitted_at
      t.datetime :processed_at

      # Filled in by matching against what we predicted for the same team,
      # week and added player.
      t.references :waiver_claim, foreign_key: true
      t.string :outcome
      t.decimal :outcome_ratio, precision: 8, scale: 4

      t.timestamps
    end

    add_index :actual_waiver_claims, [ :sleeper_transaction_id, :add_player_id ],
              unique: true, name: "index_actual_waiver_claims_on_transaction_and_player"
    add_index :actual_waiver_claims, [ :league_id, :week ]
    add_index :actual_waiver_claims, [ :roster_id, :week ]
  end
end

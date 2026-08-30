class CreateRosters < ActiveRecord::Migration[8.1]
  def change
    create_table :rosters do |t|
      t.references :league, null: false, foreign_key: true
      t.references :team, foreign_key: true

      t.integer :sleeper_roster_id, null: false
      t.string :owner_sleeper_user_id

      t.integer :wins, default: 0, null: false
      t.integer :losses, default: 0, null: false
      t.integer :ties, default: 0, null: false
      t.decimal :points_for, precision: 10, scale: 2, default: 0, null: false
      t.decimal :points_against, precision: 10, scale: 2, default: 0, null: false

      t.integer :waiver_budget_used, default: 0, null: false
      t.integer :waiver_position
      t.integer :total_moves, default: 0, null: false

      t.json :settings, default: {}, null: false

      t.timestamps
    end

    add_index :rosters, [ :league_id, :sleeper_roster_id ], unique: true
  end
end

class CreateWaiverClaims < ActiveRecord::Migration[8.1]
  def change
    create_table :waiver_claims do |t|
      t.references :league, null: false, foreign_key: true
      t.references :roster, null: false, foreign_key: true
      t.references :add_player, null: false, foreign_key: { to_table: :players }
      t.references :drop_player, foreign_key: { to_table: :players }

      t.integer :week, null: false
      t.integer :amount, null: false
      # 1 goes in first; it breaks ties when two claims of ours could both
      # land, and mirrors how Sleeper orders a manager's claims.
      t.integer :priority, null: false
      t.date :set_on

      t.text :rationale
      t.string :model
      t.decimal :cost_usd, precision: 8, scale: 4
      t.datetime :generated_at, null: false

      t.timestamps
    end

    add_index :waiver_claims, [ :roster_id, :week, :priority ], unique: true
    add_index :waiver_claims, [ :league_id, :week ]
  end
end

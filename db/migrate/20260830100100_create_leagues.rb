class CreateLeagues < ActiveRecord::Migration[8.1]
  def change
    create_table :leagues do |t|
      t.string :sleeper_league_id, null: false
      t.string :name
      t.string :season
      t.string :season_type
      t.string :sport, default: "nfl"
      t.string :status
      t.string :avatar
      t.string :draft_id
      t.string :previous_league_id
      t.integer :total_rosters

      # Waiver rules, lifted out of settings because the bid model leans on them.
      # waiver_type 2 means FAAB; waiver_budget is the season-long allowance.
      t.integer :waiver_type
      t.integer :waiver_budget
      t.integer :waiver_day_of_week
      t.integer :waiver_clear_days

      t.json :settings, default: {}, null: false
      t.json :scoring_settings, default: {}, null: false
      t.json :roster_positions, default: [], null: false

      t.datetime :rosters_synced_at

      t.timestamps
    end

    add_index :leagues, :sleeper_league_id, unique: true
    add_index :leagues, [ :sport, :season ]
  end
end

class CreatePlayers < ActiveRecord::Migration[8.1]
  def change
    create_table :players do |t|
      t.string :sleeper_player_id, null: false
      t.string :first_name
      t.string :last_name
      t.string :full_name
      t.string :search_full_name
      t.string :position
      t.json :fantasy_positions, default: [], null: false
      t.string :nfl_team
      t.string :status
      t.string :injury_status
      t.string :depth_chart_position
      t.integer :depth_chart_order
      t.integer :age
      t.integer :years_exp
      t.integer :number
      t.integer :search_rank
      t.boolean :active, default: true, null: false

      t.timestamps
    end

    add_index :players, :sleeper_player_id, unique: true
    add_index :players, :search_full_name
    add_index :players, [ :position, :active ]
  end
end

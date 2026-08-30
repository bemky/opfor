class CreateLeaguePlayers < ActiveRecord::Migration[8.1]
  def change
    create_table :league_players do |t|
      t.references :league, null: false, foreign_key: true
      t.references :player, null: false, foreign_key: true

      # While this is in the future and nobody rosters the player, he is on
      # waivers: a claim costs a sealed FAAB bid. Past it (or absent), he is a
      # plain free agent and costs nothing to add.
      t.datetime :waiver_clears_at
      t.datetime :last_added_at
      t.datetime :last_started_at

      # The raw blob, since Sleeper adds keys here without notice.
      t.json :settings, default: {}, null: false

      t.timestamps
    end

    add_index :league_players, [ :league_id, :player_id ], unique: true
    add_index :league_players, [ :league_id, :waiver_clears_at ]
  end
end

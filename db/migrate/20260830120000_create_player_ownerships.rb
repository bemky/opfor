class CreatePlayerOwnerships < ActiveRecord::Migration[8.1]
  def change
    create_table :player_ownerships do |t|
      t.references :player, null: false, foreign_key: true

      t.string  :season, null: false
      t.string  :season_type, null: false, default: "regular"
      t.integer :week, null: false
      # The league's own settings["type"], as the Sleeper app passes it.
      # Only 2 (dynasty) currently yields a distinct cohort.
      t.integer :league_type, null: false, default: 0

      # Percentages of leagues rostering / starting the player.
      t.decimal :owned, precision: 5, scale: 1
      t.decimal :started, precision: 5, scale: 1

      # For the current season Sleeper serves a live snapshot rather than an
      # archive, so we record when we took ours.
      t.datetime :captured_at, null: false

      t.timestamps
    end

    add_index :player_ownerships, [ :player_id, :season, :season_type, :week, :league_type ],
              unique: true, name: "index_player_ownerships_on_player_and_period"
    add_index :player_ownerships, [ :season, :season_type, :week, :league_type ],
              name: "index_player_ownerships_on_period"
  end
end

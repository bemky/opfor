class CreatePlayerTrends < ActiveRecord::Migration[8.1]
  def change
    create_table :player_trends do |t|
      t.references :player, null: false, foreign_key: true

      # "add" or "drop", as Sleeper's trending endpoint names them.
      t.string :trend_type, null: false
      t.integer :lookback_hours, null: false, default: 24
      t.integer :count, null: false, default: 0
      t.datetime :captured_at, null: false

      t.timestamps
    end

    add_index :player_trends, [ :player_id, :trend_type, :lookback_hours ], unique: true,
              name: "index_player_trends_on_player_and_type"
  end
end

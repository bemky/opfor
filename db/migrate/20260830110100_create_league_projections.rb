class CreateLeagueProjections < ActiveRecord::Migration[8.1]
  def change
    create_table :league_projections do |t|
      t.references :league, null: false, foreign_key: true
      t.references :player, null: false, foreign_key: true

      t.string  :season, null: false
      # The week next_week_points refers to; rest_of_season_points covers
      # this week through the end of the regular season.
      t.integer :week, null: false

      t.decimal :next_week_points, precision: 8, scale: 2
      t.decimal :rest_of_season_points, precision: 8, scale: 2
      t.boolean :rest_of_season_estimated, default: false, null: false

      t.datetime :computed_at, null: false

      t.timestamps
    end

    add_index :league_projections, [ :league_id, :player_id, :season ],
              unique: true, name: "index_league_projections_on_league_player_season"
    add_index :league_projections, [ :league_id, :next_week_points ]
    add_index :league_projections, [ :league_id, :rest_of_season_points ]
  end
end

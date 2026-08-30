class CreatePlayerProjections < ActiveRecord::Migration[8.1]
  def change
    create_table :player_projections do |t|
      t.references :player, null: false, foreign_key: true

      t.string  :season, null: false
      t.string  :season_type, null: false, default: "regular"
      # 0 holds the full-season row; 1..18 are the weekly rows.
      t.integer :week, null: false

      # The raw stat line is the source of truth: league scoring is a dot
      # product of these keys against the league's scoring_settings.
      t.json :stats, default: {}, null: false

      # Sleeper's own precomputed formats. Not used for ordering -- they only
      # match a league that happens to score exactly this way -- but kept as a
      # regression check that our scoring math still reproduces theirs.
      t.decimal :pts_ppr, precision: 8, scale: 2
      t.decimal :pts_half_ppr, precision: 8, scale: 2
      t.decimal :pts_std, precision: 8, scale: 2
      t.decimal :games, precision: 5, scale: 2

      t.datetime :source_updated_at

      t.timestamps
    end

    add_index :player_projections, [ :player_id, :season, :season_type, :week ],
              unique: true, name: "index_player_projections_on_player_and_week"
    add_index :player_projections, [ :season, :season_type, :week ]
  end
end

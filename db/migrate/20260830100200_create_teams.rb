class CreateTeams < ActiveRecord::Migration[8.1]
  def change
    create_table :teams do |t|
      t.references :league, null: false, foreign_key: true
      t.references :manager, foreign_key: true

      t.string :sleeper_user_id, null: false
      t.string :display_name
      t.string :team_name
      t.string :avatar
      t.boolean :is_owner, default: false, null: false
      t.json :metadata, default: {}, null: false

      t.timestamps
    end

    add_index :teams, [ :league_id, :sleeper_user_id ], unique: true
  end
end

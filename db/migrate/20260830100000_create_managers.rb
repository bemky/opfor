class CreateManagers < ActiveRecord::Migration[8.1]
  def change
    create_table :managers do |t|
      t.string :sleeper_user_id, null: false
      t.string :username
      t.string :display_name
      t.string :avatar
      t.datetime :leagues_synced_at

      t.timestamps
    end

    add_index :managers, :sleeper_user_id, unique: true
    add_index :managers, :username
  end
end

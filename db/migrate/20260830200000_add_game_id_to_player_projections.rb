class AddGameIdToPlayerProjections < ActiveRecord::Migration[8.1]
  def change
    # Sleeper's own id for the game this row's projection is for. Null means
    # the player's team is not playing that week, which is the only reliable
    # bye-week signal the projections payload carries.
    add_column :player_projections, :game_id, :string
  end
end

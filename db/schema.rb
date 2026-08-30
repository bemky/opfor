# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_08_30_200000) do
  create_table "actual_waiver_claims", force: :cascade do |t|
    t.integer "add_player_id", null: false
    t.integer "amount", default: 0, null: false
    t.datetime "created_at", null: false
    t.integer "drop_player_id"
    t.integer "league_id", null: false
    t.string "outcome"
    t.decimal "outcome_ratio", precision: 8, scale: 4
    t.datetime "processed_at"
    t.integer "roster_id", null: false
    t.integer "sequence"
    t.string "sleeper_transaction_id", null: false
    t.string "status", null: false
    t.datetime "submitted_at"
    t.datetime "updated_at", null: false
    t.integer "waiver_claim_id"
    t.integer "week", null: false
    t.index ["add_player_id"], name: "index_actual_waiver_claims_on_add_player_id"
    t.index ["drop_player_id"], name: "index_actual_waiver_claims_on_drop_player_id"
    t.index ["league_id", "week"], name: "index_actual_waiver_claims_on_league_id_and_week"
    t.index ["league_id"], name: "index_actual_waiver_claims_on_league_id"
    t.index ["roster_id", "week"], name: "index_actual_waiver_claims_on_roster_id_and_week"
    t.index ["roster_id"], name: "index_actual_waiver_claims_on_roster_id"
    t.index ["sleeper_transaction_id", "add_player_id"], name: "index_actual_waiver_claims_on_transaction_and_player", unique: true
    t.index ["waiver_claim_id"], name: "index_actual_waiver_claims_on_waiver_claim_id"
  end

  create_table "league_players", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.datetime "last_added_at"
    t.datetime "last_started_at"
    t.integer "league_id", null: false
    t.integer "player_id", null: false
    t.json "settings", default: {}, null: false
    t.datetime "updated_at", null: false
    t.datetime "waiver_clears_at"
    t.index ["league_id", "player_id"], name: "index_league_players_on_league_id_and_player_id", unique: true
    t.index ["league_id", "waiver_clears_at"], name: "index_league_players_on_league_id_and_waiver_clears_at"
    t.index ["league_id"], name: "index_league_players_on_league_id"
    t.index ["player_id"], name: "index_league_players_on_player_id"
  end

  create_table "league_projections", force: :cascade do |t|
    t.datetime "computed_at", null: false
    t.datetime "created_at", null: false
    t.integer "league_id", null: false
    t.decimal "next_week_points", precision: 8, scale: 2
    t.integer "player_id", null: false
    t.boolean "rest_of_season_estimated", default: false, null: false
    t.decimal "rest_of_season_points", precision: 8, scale: 2
    t.string "season", null: false
    t.datetime "updated_at", null: false
    t.integer "week", null: false
    t.index ["league_id", "next_week_points"], name: "index_league_projections_on_league_id_and_next_week_points"
    t.index ["league_id", "player_id", "season"], name: "index_league_projections_on_league_player_season", unique: true
    t.index ["league_id", "rest_of_season_points"], name: "idx_on_league_id_rest_of_season_points_c0bbbee681"
    t.index ["league_id"], name: "index_league_projections_on_league_id"
    t.index ["player_id"], name: "index_league_projections_on_player_id"
  end

  create_table "leagues", force: :cascade do |t|
    t.string "avatar"
    t.datetime "created_at", null: false
    t.string "draft_id"
    t.string "name"
    t.string "previous_league_id"
    t.json "roster_positions", default: [], null: false
    t.datetime "rosters_synced_at"
    t.json "scoring_settings", default: {}, null: false
    t.string "season"
    t.string "season_type"
    t.json "settings", default: {}, null: false
    t.string "sleeper_league_id", null: false
    t.string "sport", default: "nfl"
    t.string "status"
    t.integer "total_rosters"
    t.datetime "updated_at", null: false
    t.integer "waiver_budget"
    t.integer "waiver_clear_days"
    t.integer "waiver_day_of_week"
    t.integer "waiver_type"
    t.index ["sleeper_league_id"], name: "index_leagues_on_sleeper_league_id", unique: true
    t.index ["sport", "season"], name: "index_leagues_on_sport_and_season"
  end

  create_table "managers", force: :cascade do |t|
    t.string "avatar"
    t.datetime "created_at", null: false
    t.string "display_name"
    t.datetime "leagues_synced_at"
    t.string "sleeper_user_id", null: false
    t.datetime "updated_at", null: false
    t.string "username"
    t.index ["sleeper_user_id"], name: "index_managers_on_sleeper_user_id", unique: true
    t.index ["username"], name: "index_managers_on_username"
  end

  create_table "player_ownerships", force: :cascade do |t|
    t.datetime "captured_at", null: false
    t.datetime "created_at", null: false
    t.integer "league_type", default: 0, null: false
    t.decimal "owned", precision: 5, scale: 1
    t.integer "player_id", null: false
    t.string "season", null: false
    t.string "season_type", default: "regular", null: false
    t.decimal "started", precision: 5, scale: 1
    t.datetime "updated_at", null: false
    t.integer "week", null: false
    t.index ["player_id", "season", "season_type", "week", "league_type"], name: "index_player_ownerships_on_player_and_period", unique: true
    t.index ["player_id"], name: "index_player_ownerships_on_player_id"
    t.index ["season", "season_type", "week", "league_type"], name: "index_player_ownerships_on_period"
  end

  create_table "player_projections", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "game_id"
    t.decimal "games", precision: 5, scale: 2
    t.integer "player_id", null: false
    t.decimal "pts_half_ppr", precision: 8, scale: 2
    t.decimal "pts_ppr", precision: 8, scale: 2
    t.decimal "pts_std", precision: 8, scale: 2
    t.string "season", null: false
    t.string "season_type", default: "regular", null: false
    t.datetime "source_updated_at"
    t.json "stats", default: {}, null: false
    t.datetime "updated_at", null: false
    t.integer "week", null: false
    t.index ["player_id", "season", "season_type", "week"], name: "index_player_projections_on_player_and_week", unique: true
    t.index ["player_id"], name: "index_player_projections_on_player_id"
    t.index ["season", "season_type", "week"], name: "index_player_projections_on_season_and_season_type_and_week"
  end

  create_table "player_trends", force: :cascade do |t|
    t.datetime "captured_at", null: false
    t.integer "count", default: 0, null: false
    t.datetime "created_at", null: false
    t.integer "lookback_hours", default: 24, null: false
    t.integer "player_id", null: false
    t.string "trend_type", null: false
    t.datetime "updated_at", null: false
    t.index ["player_id", "trend_type", "lookback_hours"], name: "index_player_trends_on_player_and_type", unique: true
    t.index ["player_id"], name: "index_player_trends_on_player_id"
  end

  create_table "players", force: :cascade do |t|
    t.boolean "active", default: true, null: false
    t.integer "age"
    t.datetime "created_at", null: false
    t.integer "depth_chart_order"
    t.string "depth_chart_position"
    t.json "fantasy_positions", default: [], null: false
    t.string "first_name"
    t.string "full_name"
    t.string "injury_status"
    t.string "last_name"
    t.string "nfl_team"
    t.integer "number"
    t.string "position"
    t.string "search_full_name"
    t.integer "search_rank"
    t.string "sleeper_player_id", null: false
    t.string "status"
    t.datetime "updated_at", null: false
    t.integer "years_exp"
    t.index ["position", "active"], name: "index_players_on_position_and_active"
    t.index ["search_full_name"], name: "index_players_on_search_full_name"
    t.index ["sleeper_player_id"], name: "index_players_on_sleeper_player_id", unique: true
  end

  create_table "roster_players", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.integer "player_id", null: false
    t.boolean "reserve", default: false, null: false
    t.integer "roster_id", null: false
    t.boolean "starter", default: false, null: false
    t.boolean "taxi", default: false, null: false
    t.datetime "updated_at", null: false
    t.index ["player_id"], name: "index_roster_players_on_player_id"
    t.index ["roster_id", "player_id"], name: "index_roster_players_on_roster_id_and_player_id", unique: true
    t.index ["roster_id"], name: "index_roster_players_on_roster_id"
  end

  create_table "rosters", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.integer "league_id", null: false
    t.integer "losses", default: 0, null: false
    t.string "owner_sleeper_user_id"
    t.decimal "points_against", precision: 10, scale: 2, default: "0.0", null: false
    t.decimal "points_for", precision: 10, scale: 2, default: "0.0", null: false
    t.json "settings", default: {}, null: false
    t.integer "sleeper_roster_id", null: false
    t.integer "team_id"
    t.integer "ties", default: 0, null: false
    t.integer "total_moves", default: 0, null: false
    t.datetime "updated_at", null: false
    t.integer "waiver_budget_used", default: 0, null: false
    t.integer "waiver_position"
    t.integer "wins", default: 0, null: false
    t.index ["league_id", "sleeper_roster_id"], name: "index_rosters_on_league_id_and_sleeper_roster_id", unique: true
    t.index ["league_id"], name: "index_rosters_on_league_id"
    t.index ["team_id"], name: "index_rosters_on_team_id"
  end

  create_table "teams", force: :cascade do |t|
    t.string "avatar"
    t.datetime "created_at", null: false
    t.string "display_name"
    t.boolean "is_owner", default: false, null: false
    t.integer "league_id", null: false
    t.integer "manager_id"
    t.json "metadata", default: {}, null: false
    t.string "sleeper_user_id", null: false
    t.string "team_name"
    t.datetime "updated_at", null: false
    t.index ["league_id", "sleeper_user_id"], name: "index_teams_on_league_id_and_sleeper_user_id", unique: true
    t.index ["league_id"], name: "index_teams_on_league_id"
    t.index ["manager_id"], name: "index_teams_on_manager_id"
  end

  create_table "waiver_claims", force: :cascade do |t|
    t.integer "add_player_id", null: false
    t.integer "amount", null: false
    t.decimal "cost_usd", precision: 8, scale: 4
    t.datetime "created_at", null: false
    t.integer "drop_player_id"
    t.datetime "generated_at", null: false
    t.integer "league_id", null: false
    t.string "model"
    t.integer "priority", null: false
    t.text "rationale"
    t.integer "roster_id", null: false
    t.date "set_on"
    t.datetime "updated_at", null: false
    t.integer "waiver_prediction_run_id", null: false
    t.integer "week", null: false
    t.index ["add_player_id"], name: "index_waiver_claims_on_add_player_id"
    t.index ["drop_player_id"], name: "index_waiver_claims_on_drop_player_id"
    t.index ["league_id", "week"], name: "index_waiver_claims_on_league_id_and_week"
    t.index ["league_id"], name: "index_waiver_claims_on_league_id"
    t.index ["roster_id"], name: "index_waiver_claims_on_roster_id"
    t.index ["waiver_prediction_run_id", "roster_id", "priority"], name: "index_waiver_claims_on_run_roster_priority", unique: true
    t.index ["waiver_prediction_run_id"], name: "index_waiver_claims_on_waiver_prediction_run_id"
  end

  create_table "waiver_prediction_runs", force: :cascade do |t|
    t.integer "claims_count", default: 0, null: false
    t.decimal "cost_usd", precision: 8, scale: 4, default: "0.0"
    t.datetime "created_at", null: false
    t.text "error"
    t.datetime "finished_at"
    t.integer "league_id", null: false
    t.string "model"
    t.integer "output_tokens"
    t.integer "prompt_tokens"
    t.datetime "started_at", null: false
    t.string "status", default: "running", null: false
    t.integer "teams_failed", default: 0, null: false
    t.integer "teams_predicted", default: 0, null: false
    t.integer "teams_total", default: 0, null: false
    t.datetime "updated_at", null: false
    t.integer "week", null: false
    t.index ["league_id", "week", "started_at"], name: "idx_on_league_id_week_started_at_6d583cea43"
    t.index ["league_id"], name: "index_waiver_prediction_runs_on_league_id"
  end

  create_table "waiver_prediction_teams", force: :cascade do |t|
    t.integer "claims_count", default: 0, null: false
    t.json "context", default: {}, null: false
    t.decimal "cost_usd", precision: 8, scale: 4
    t.datetime "created_at", null: false
    t.text "error"
    t.datetime "finished_at"
    t.string "model"
    t.integer "output_tokens"
    t.integer "prompt_tokens"
    t.integer "roster_id", null: false
    t.datetime "started_at"
    t.string "status", default: "pending", null: false
    t.text "system_prompt"
    t.datetime "updated_at", null: false
    t.text "user_prompt"
    t.integer "waiver_prediction_run_id", null: false
    t.index ["roster_id"], name: "index_waiver_prediction_teams_on_roster_id"
    t.index ["waiver_prediction_run_id", "roster_id"], name: "index_prediction_contexts_on_run_and_roster", unique: true
    t.index ["waiver_prediction_run_id", "status"], name: "index_prediction_teams_on_run_and_status"
    t.index ["waiver_prediction_run_id"], name: "index_waiver_prediction_teams_on_waiver_prediction_run_id"
  end

  add_foreign_key "actual_waiver_claims", "leagues"
  add_foreign_key "actual_waiver_claims", "players", column: "add_player_id"
  add_foreign_key "actual_waiver_claims", "players", column: "drop_player_id"
  add_foreign_key "actual_waiver_claims", "rosters"
  add_foreign_key "actual_waiver_claims", "waiver_claims"
  add_foreign_key "league_players", "leagues"
  add_foreign_key "league_players", "players"
  add_foreign_key "league_projections", "leagues"
  add_foreign_key "league_projections", "players"
  add_foreign_key "player_ownerships", "players"
  add_foreign_key "player_projections", "players"
  add_foreign_key "player_trends", "players"
  add_foreign_key "roster_players", "players"
  add_foreign_key "roster_players", "rosters"
  add_foreign_key "rosters", "leagues"
  add_foreign_key "rosters", "teams"
  add_foreign_key "teams", "leagues"
  add_foreign_key "teams", "managers"
  add_foreign_key "waiver_claims", "leagues"
  add_foreign_key "waiver_claims", "players", column: "add_player_id"
  add_foreign_key "waiver_claims", "players", column: "drop_player_id"
  add_foreign_key "waiver_claims", "rosters"
  add_foreign_key "waiver_claims", "waiver_prediction_runs"
  add_foreign_key "waiver_prediction_runs", "leagues"
  add_foreign_key "waiver_prediction_teams", "rosters"
  add_foreign_key "waiver_prediction_teams", "waiver_prediction_runs"
end

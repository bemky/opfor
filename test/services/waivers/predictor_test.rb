require "test_helper"

module Waivers
  class PredictorTest < ActiveSupport::TestCase
    setup do
      @league = leagues(:faab)
      @league.update!(roster_positions: %w[QB RB WR FLEX BN BN], settings: { "type" => 3 })
      @roster = rosters(:ben)          # $65 FAAB remaining
      @candidate = players(:free_wr)   # unrostered

      LeaguePlayer.create!(league: @league, player: @candidate,
                           waiver_clears_at: 2.days.from_now, settings: {})
      LeagueProjection.create!(league: @league, player: @candidate, season: @league.season,
                               week: 1, next_week_points: 14.0, rest_of_season_points: 180.0,
                               computed_at: Time.current)

      @snapshot = Snapshot.new(@league, week: 1)
      @run = WaiverPredictionRun.create!(league: @league, week: 1, started_at: Time.current)
    end

    def predict(json, roster: @roster)
      client = StubLlmClient.new(json)
      [ Predictor.new(@snapshot, run: @run, client: client).call(roster), client ]
    end

    def claim_json(overrides = {})
      JSON.generate([ { "add_player_id" => "5849", "drop_player_id" => nil, "amount" => 25,
                        "priority" => 1, "set_on" => "2026-09-01",
                        "rationale" => "Needs a starting receiver." }.merge(overrides) ])
    end

    test "persists a well-formed claim" do
      claims, = predict(claim_json)

      claim = claims.sole
      assert_equal @candidate, claim.add_player
      assert_equal 25, claim.amount
      assert_equal 1, claim.priority
      assert_equal Date.new(2026, 9, 1), claim.set_on
      assert_equal "Needs a starting receiver.", claim.rationale
      assert_equal "stub", claim.model
    end

    test "an empty array is a valid prediction" do
      claims, = predict("[]")

      assert_empty claims
    end

    test "tolerates a fenced code block" do
      claims, = predict("```json\n#{claim_json}\n```")

      assert_equal 1, claims.size
    end

    test "tolerates prose around the array" do
      claims, = predict("Here you go:\n#{claim_json}\nHope that helps.")

      assert_equal 1, claims.size
    end

    test "raises when the answer is not JSON at all" do
      assert_raises(PredictionError) { predict("I cannot help with that.") }
    end

    test "the prompt is kept verbatim so it can be inspected later" do
      _, client = predict("[]")

      stored = @run.waiver_prediction_contexts.sole
      assert_equal @roster, stored.roster
      assert_equal client.last_prompt, stored.user_prompt
      assert_equal client.prompts.last[:system], stored.system_prompt
      assert_equal "Free Receiver", stored.situation.dig("waiver_candidates", "WR", 0, "name")
    end

    test "a team whose prediction fails still leaves behind what it was asked" do
      client = StubLlmClient.new("[]")
      client.error = Gemini::ConfigurationError.new("no key")

      assert_raises(Gemini::ConfigurationError) do
        Predictor.new(@snapshot, run: @run, client: client).call(@roster)
      end

      assert_equal 1, @run.waiver_prediction_contexts.count
    end

    test "re-predicting a team overwrites its stored prompt" do
      predict("[]")

      assert_no_difference -> { @run.waiver_prediction_contexts.count } do
        predict(claim_json)
      end
    end

    test "the model is constrained by the response schema" do
      _, client = predict("[]")

      assert_equal Prompt::RESPONSE_SCHEMA, client.last_schema
    end

    test "drops a claim for a player who is not on waivers" do
      claims, = predict(claim_json("add_player_id" => "4034"))

      assert_empty claims
    end

    test "drops a bid the team cannot afford" do
      claims, = predict(claim_json("amount" => 66))

      assert_empty claims
    end

    test "the budget binds across the whole set of sealed bids" do
      json = JSON.generate([
        { "add_player_id" => "5849", "amount" => 40, "priority" => 1 },
        { "add_player_id" => "5849", "amount" => 40, "priority" => 2 }
      ])

      claims, = predict(json)

      assert_equal 1, claims.size
      assert_equal 40, claims.sole.amount
    end

    test "ignores a second claim on the same player" do
      other = Player.create!(sleeper_player_id: "9001", full_name: "Second Guy",
                             position: "RB", active: true)
      LeaguePlayer.create!(league: @league, player: other,
                           waiver_clears_at: 2.days.from_now, settings: {})
      LeagueProjection.create!(league: @league, player: other, season: @league.season,
                               week: 1, next_week_points: 9.0, computed_at: Time.current)

      json = JSON.generate([
        { "add_player_id" => "5849", "amount" => 10, "priority" => 1 },
        { "add_player_id" => "5849", "amount" => 5, "priority" => 2 },
        { "add_player_id" => "9001", "amount" => 5, "priority" => 3 }
      ])

      claims = Predictor.new(Snapshot.new(@league, week: 1), run: @run, client: StubLlmClient.new(json)).call(@roster)

      assert_equal %w[5849 9001], claims.map { |c| c.add_player.sleeper_player_id }
    end

    test "a drop the team does not own is discarded, keeping the claim" do
      claims, = predict(claim_json("drop_player_id" => "9999"))

      assert_nil claims.sole.drop_player
    end

    test "keeps a drop the team does own" do
      claims, = predict(claim_json("drop_player_id" => "4034"))

      assert_equal players(:rostered_rb), claims.sole.drop_player
    end

    test "duplicate priorities are renumbered rather than colliding" do
      other = Player.create!(sleeper_player_id: "9002", full_name: "Third Guy",
                             position: "RB", active: true)
      LeaguePlayer.create!(league: @league, player: other,
                           waiver_clears_at: 2.days.from_now, settings: {})
      LeagueProjection.create!(league: @league, player: other, season: @league.season,
                               week: 1, next_week_points: 9.0, computed_at: Time.current)

      json = JSON.generate([
        { "add_player_id" => "5849", "amount" => 5, "priority" => 1 },
        { "add_player_id" => "9002", "amount" => 5, "priority" => 1 }
      ])

      claims = Predictor.new(Snapshot.new(@league, week: 1), run: @run, client: StubLlmClient.new(json)).call(@roster)

      assert_equal [ 1, 2 ], claims.map(&:priority).sort
    end

    test "an unparseable set_on is stored as nil rather than failing" do
      claims, = predict(claim_json("set_on" => "next Tuesday"))

      assert_nil claims.sole.set_on
    end

    test "caps the number of claims" do
      json = JSON.generate(Array.new(8) { |i| { "add_player_id" => "5849", "amount" => 1, "priority" => i + 1 } })

      claims, = predict(json)

      assert_operator claims.size, :<=, Predictor::MAX_CLAIMS
    end

    test "re-predicting within a run replaces that run's answer" do
      predict(claim_json)

      assert_no_difference -> { @run.waiver_claims.where(roster: @roster).count } do
        predict(claim_json("amount" => 30))
      end

      assert_equal 30, @run.waiver_claims.find_by(roster: @roster).amount
    end

    test "a second run keeps its own claims rather than clobbering the first" do
      predict(claim_json("amount" => 25))
      first = @run

      @run = WaiverPredictionRun.create!(league: @league, week: 1, started_at: Time.current)
      predict(claim_json("amount" => 60, "priority" => 1))

      assert_equal 25, first.waiver_claims.sole.amount
      assert_equal 60, @run.waiver_claims.sole.amount
    end

    test "the prompt carries the situation and the guillotine objective" do
      _, client = predict("[]")

      assert_includes client.last_prompt, "guillotine"
      assert_includes client.last_prompt, "Free Receiver"
      assert_includes client.last_prompt, "faab_remaining"
      # Rostered players must not appear as things to claim.
      assert_includes client.last_prompt, "waiver_candidates"
    end

    test "the objective explains that chopped rosters refill the pool" do
      _, client = predict("[]")

      assert_includes client.last_prompt, "all 6 players"
      assert_includes client.last_prompt, "released onto the"
      assert_includes client.last_prompt, "removes a bidder"
    end

    test "the objective counts the chops still to come" do
      _, client = predict("[]")

      # Two rosters in the fixture league, so one more elimination.
      assert_includes client.last_prompt, "2 teams remain"
      assert_includes client.last_prompt, "1 more times"
    end

    test "the context carries the pool arithmetic" do
      _, client = predict("[]")

      assert_includes client.last_prompt, "released_when_a_team_is_chopped"
      assert_includes client.last_prompt, "chops_remaining"
      assert_includes client.last_prompt, "on_waivers_now"
    end

    test "a standard league gets the standard objective instead" do
      @league.update!(settings: { "type" => 0 })
      _, client = predict("[]")

      assert_not_includes client.last_prompt, "guillotine"
      assert_includes client.last_prompt, "Standard league"
    end
  end
end

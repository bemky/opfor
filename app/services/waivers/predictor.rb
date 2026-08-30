module Waivers
  # Asks Claude what one team will claim, then validates the answer against
  # the situation it was given before persisting it.
  #
  # The model is asked for JSON, but nothing downstream trusts that it got it
  # right: unknown players, bids past the budget, duplicate priorities and
  # drops the team does not own are all dropped here rather than stored.
  class Predictor
    MAX_CLAIMS = 5

    # The last model response, so a caller can bill a team that was predicted
    # to sit the week out -- its call cost the same as anyone else's.
    attr_reader :snapshot, :client, :run, :team, :last_response

    def initialize(snapshot, run:, team: nil, client: Waivers.client)
      @snapshot = snapshot
      @run = run
      @team = team
      @client = client
    end

    # Returns the persisted WaiverClaim rows for this roster.
    def call(roster)
      context = snapshot.context_for(roster)
      prompt = Prompt.new(context: context, league: snapshot.league)
      # Recorded before the call, so a team whose prediction blows up still
      # leaves behind what it was asked.
      record_prompt(roster, prompt, context)

      @last_response = client.complete(prompt: prompt.user, system: prompt.system,
                                       schema: Prompt::RESPONSE_SCHEMA)

      claims = parse(last_response.text)
      persist(roster, claims, last_response)
    end

    private

    def record_prompt(roster, prompt, context)
      record = team || WaiverPredictionTeam.find_or_initialize_by(
        waiver_prediction_run: run, roster: roster
      )
      record.update!(system_prompt: prompt.system, user_prompt: prompt.user, context: context)
    end

    # The model is told not to fence its JSON, but a stray ```json wrapper is
    # the single most common way that instruction is missed.
    def parse(text)
      body = text.to_s.strip
                 .delete_prefix("```json").delete_prefix("```")
                 .delete_suffix("```").strip

      # Fall back to the first bracketed array if it wrapped the answer in a
      # sentence anyway.
      body = body[body.index("[")..body.rindex("]")].to_s if body.start_with?("[") == false && body.include?("[")

      parsed = JSON.parse(body)
      parsed.is_a?(Array) ? parsed : []
    rescue JSON::ParserError, TypeError
      raise PredictionError, "the model did not return a JSON array: #{text.to_s.first(300)}"
    end

    def persist(roster, claims, response)
      valid = validate(roster, claims)

      WaiverClaim.transaction do
        # Scoped to this run, so re-running never mixes answers from two
        # passes and a failed team simply contributes nothing.
        run.waiver_claims.where(roster: roster).delete_all

        valid.map do |claim|
          WaiverClaim.create!(
            league: snapshot.league,
            roster: roster,
            waiver_prediction_run: run,
            add_player: claim[:add_player],
            drop_player: claim[:drop_player],
            week: snapshot.week,
            amount: claim[:amount],
            priority: claim[:priority],
            set_on: claim[:set_on],
            rationale: claim[:rationale],
            model: response.model,
            cost_usd: response.cost_usd,
            generated_at: Time.current
          )
        end
      end
    end

    # Everything here is a check on the model, not on Sleeper.
    def validate(roster, claims)
      addable = snapshot.candidates.values.flatten.index_by(&:sleeper_player_id)
      droppable = roster.players.index_by(&:sleeper_player_id)
      budget = roster.faab_remaining || snapshot.league.waiver_budget.to_i
      spent = 0
      seen_priorities = []
      seen_players = []

      claims.first(MAX_CLAIMS).filter_map.with_index(1) do |claim, index|
        add = addable[claim["add_player_id"].to_s]
        next if add.nil?
        # One claim per player: a manager cannot bid twice on the same man.
        next if seen_players.include?(add.id)

        amount = claim["amount"].to_i
        next if amount.negative?
        # Sealed bids are all charged if they land, so the budget binds
        # across the whole set, not per claim.
        next if spent + amount > budget

        priority = claim["priority"].to_i
        priority = index unless priority.positive? && seen_priorities.exclude?(priority)

        spent += amount
        seen_priorities << priority
        seen_players << add.id

        { add_player: add,
          drop_player: droppable[claim["drop_player_id"].to_s],
          amount: amount,
          priority: priority,
          set_on: parse_date(claim["set_on"]),
          rationale: claim["rationale"].to_s.presence }
      end
    end

    # Strict ISO only. Date.parse is lenient enough to turn "next Tuesday"
    # into a real date, which is worse than storing nothing.
    def parse_date(value)
      Date.iso8601(value.to_s)
    rescue Date::Error, TypeError
      nil
    end
  end
end

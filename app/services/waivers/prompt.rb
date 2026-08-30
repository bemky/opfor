module Waivers
  # Builds the system and user messages asking Claude to predict one team's
  # waiver claims.
  class Prompt
    # Gemini's structured-output schema, so the model is constrained to emit
    # this shape rather than merely asked to. Types are the OpenAPI subset
    # Gemini accepts, in upper case.
    RESPONSE_SCHEMA = {
      type: "ARRAY",
      items: {
        type: "OBJECT",
        properties: {
          add_player_id: { type: "STRING" },
          drop_player_id: { type: "STRING", nullable: true },
          amount: { type: "INTEGER" },
          priority: { type: "INTEGER" },
          set_on: { type: "STRING", nullable: true },
          rationale: { type: "STRING" }
        },
        required: %w[add_player_id amount priority rationale],
        propertyOrdering: %w[add_player_id drop_player_id amount priority set_on rationale]
      }
    }.freeze

    SCHEMA = <<~JSON.freeze
      [
        {
          "add_player_id": "string, from waiver_candidates",
          "drop_player_id": "string from the team's roster, or null if a bench slot is free",
          "amount": "integer dollars, 0..faab_remaining",
          "priority": "integer, 1 first; breaks ties when two of this team's claims could both land",
          "set_on": "YYYY-MM-DD, the date waivers process",
          "rationale": "one sentence"
        }
      ]
    JSON

    def guillotine_objective
      roster_size = Array(league.roster_positions).size
      teams = context.dig(:league, :teams_remaining).to_i

      <<~TEXT
        This is a guillotine league. There are no head-to-head matchups and no
        playoffs. Every week the single lowest-scoring team is eliminated, and
        its entire roster -- all #{roster_size} players -- is released onto the
        waiver wire for the following week. #{teams} teams remain, so that will
        happen roughly #{[ teams - 1, 0 ].max} more times.

        Two forces pull against each other, and the tension between them is the
        whole game.

        SAFETY NOW. FAAB has no salvage value to an eliminated manager. Every
        dollar a chopped team was saving is burned. A team sitting near the
        floor should therefore spend heavily this week, because a dollar it
        keeps is a dollar it may never get to use.

        POWER LATER. Every chop does two things at once: it dumps a full
        roster of established starters onto waivers, and it removes a bidder.
        The pool improves and the competition thins at the same time, so the
        same dollar buys strictly more next week than it does this week. This
        week's candidates are the leftovers of a league that is still full;
        next week's include somebody's actual starting lineup.

        Overspend on a marginal upgrade now and you are outbid later when
        genuinely better players land. Hoard while sitting on the floor and
        there is no later.

        Consequences worth reasoning through:

        - The floor rises every week. Survivors absorb the released talent, so
          the score needed to avoid last place climbs as the league shrinks.
          Being comfortable this week does not mean being comfortable in three.
        - Points above the floor are nearly worthless; points that lift a team
          off it are worth almost anything. Bids should scale with how much
          danger a team is in, not with a player's raw projection.
        - A bye is a zero in a slot that cannot be left empty, and a zero in
          the wrong week is elimination. A team with starters off in a coming
          week has to buy cover before the week arrives, and knows the price
          only goes up as the bye gets closer.
        - A manager's willingness to pay tracks how many weeks they expect to
          survive. A team near the bottom is discounting the future steeply. A
          team near the top is bidding for the endgame and can wait.
        - Every rival reasons the same way. The contested players are the ones
          that lift several teams off the floor at once, and the safe teams are
          the ones keeping dry powder for the richer pools to come.
      TEXT
    end

    STANDARD_OBJECTIVE = <<~TEXT.freeze
      Standard league. The objective is to maximise expected points and
      season-long roster strength, balancing next week against the rest of
      the season.
    TEXT

    SYSTEM = <<~TEXT.freeze
      You are modelling how experienced fantasy football managers bid on the
      waiver wire. You are predicting what a specific manager will actually
      do, not advising them -- so account for ordinary human behaviour,
      including overbidding on a name and reluctance to drop a recognisable
      player.

      Answer with JSON only: no prose, no markdown, no code fences.
    TEXT

    attr_reader :context, :league

    def initialize(context:, league:)
      @context = context
      @league = league
    end

    def system
      SYSTEM
    end

    def user
      <<~TEXT
        #{league.guillotine? ? guillotine_objective : STANDARD_OBJECTIVE}
        Predict the waiver claims this team will submit this week.

        Rules:
        - Only players in waiver_candidates can be claimed. Plain free agents
          are excluded on purpose: the manager could already have taken one
          for nothing, so anything predictable about that choice happened
          before waivers.
        - Bids are sealed and simultaneous. Every rival is bidding too, and
          their faab_remaining is given.
        - Total of all amounts must not exceed the team's faab_remaining.
        - A drop is required only when there is no free bench slot. Prefer
          dropping the lowest-projected bench player.
        - Return between 0 and 5 claims. An empty array is a valid and often
          correct answer: a safe team with little to gain this week is usually
          right to keep its budget for the deeper pool coming after the next
          chop.
        - Bid what this manager will actually bid, not what a spreadsheet says
          is optimal. Sizing should be legible as a human decision -- round
          numbers, a premium for a recognisable name, reluctance to drop a
          player they drafted.

        Byes are one of the few things that reliably push a bid above the
        going rate, so read them before pricing:

        - team.upcoming_byes lists the weeks ahead where this roster loses
          players, which of them are current starters, and how many points go
          with them. weeks_away of 0 or 1 is urgent; a bye five weeks out is
          a reason to prefer a player, not to overpay for one.
        - Every waiver candidate carries its own bye_week. A candidate who is
          off in the very week he would be needed does not solve the problem,
          and a manager who notices that pays less. One who covers the hole
          is worth more than his projection alone says.
        - rivals[].starters_on_bye is the same pressure on everyone else. A
          player several teams need to cover the same week goes for more than
          one nobody else is short of.

        Anchor the amounts on what this league has really paid.
        league.recent_bids lists claims already processed, winning and losing;
        team.bidding_history is this manager's own record. Read them before
        picking a number:

        - The winning bids set the going rate. The losing ones set the floor a
          bid has to clear, which is the more useful half.
        - Managers are consistent. A team whose history is $2 nibbles does not
          suddenly bid $200, and one who has twice paid over the odds will
          again.
        - `we_predicted`, `our_error` and `median_prediction_deviation` are how
          our previous guesses for this manager scored. A positive error means
          we bid too low for them last time. Correct for it.
        - With no history at all, say so to yourself and fall back on the
          budget: early-season bids in a fresh league cluster low because
          nobody has calibrated yet either.
        - priority is unique per claim, starting at 1.

        Return an array of waiver wire claims with exactly this shape:

        #{SCHEMA}

        Situation:

        #{JSON.pretty_generate(context)}
      TEXT
    end
  end
end

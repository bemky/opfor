module Waivers
  # Builds the system and user messages asking Claude to predict one team's
  # waiver claims.
  class Prompt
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

    GUILLOTINE_OBJECTIVE = <<~TEXT.freeze
      This is a guillotine league: there are no head-to-head matchups. Every
      week the lowest-scoring team is eliminated and its roster is released.
      The objective is therefore survival, not margin -- a manager needs to
      clear the weekly floor, not to win. That changes bidding in ways worth
      being explicit about:

      - Points above the floor are worth far less than points that lift a team
        off it. A team projected last should bid aggressively; a comfortable
        team should hoard.
      - FAAB has no salvage value to an eliminated manager, so a team in real
        danger this week rationally spends a large share of what is left.
      - Rest-of-season value matters less than it would in a normal league,
        and less the closer a team is to the floor.
      - Every rival is reasoning the same way, so the contested players are
        the ones that move several teams off the floor at once.
    TEXT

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
        #{league.guillotine? ? GUILLOTINE_OBJECTIVE : STANDARD_OBJECTIVE}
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
          correct answer for a comfortable team with little to gain.
        - priority is unique per claim, starting at 1.

        Return an array of waiver wire claims with exactly this shape:

        #{SCHEMA}

        Situation:

        #{JSON.pretty_generate(context)}
      TEXT
    end
  end
end

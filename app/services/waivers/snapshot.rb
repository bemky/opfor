module Waivers
  # Everything the bid model needs to know about a league on waiver day,
  # loaded once and reused for every team.
  #
  # Deliberately excludes plain free agents: if a manager wanted one they
  # could already have taken him for nothing, so anything predictable about
  # that decision has been made before waivers run.
  class Snapshot
    CANDIDATES_PER_POSITION = 10
    # How much history to hand the model. Enough to anchor a price, not so
    # much that the situation drowns in it.
    LEAGUE_BID_HISTORY = 25
    TEAM_BID_HISTORY = 10

    Team = Struct.new(:roster, :lineup, :points, :rank, :faab_remaining, keyword_init: true)

    attr_reader :league, :week

    def initialize(league, week:, candidates_per_position: CANDIDATES_PER_POSITION)
      @league = league
      @week = week
      @candidates_per_position = candidates_per_position
    end

    def teams
      @teams ||= begin
        scored = league.rosters.includes(team: :manager).map do |roster|
          lineup = Lineup.optimal(roster_players[roster.id] || [], league.roster_positions,
                                  points: method(:points_for))
          Team.new(roster: roster, lineup: lineup, points: lineup.points,
                   faab_remaining: roster.faab_remaining)
        end

        scored.sort_by { |team| -team.points }
              .each_with_index { |team, index| team.rank = index + 1 }
      end
    end

    def team_for(roster)
      teams.find { |team| team.roster.id == roster.id }
    end

    # Waiver-eligible players only, best next week first, grouped by position.
    def candidates
      # The signal scopes each append their own columns, so the base row has
      # to be asked for explicitly.
      @candidates ||= league.free_agents
                            .where(position: league.eligible_positions)
                            .on_waivers_in(league)
                            .select("players.*")
                            .with_league_projection(league)
                            .with_ownership(season: league.season, week: ownership_week,
                                            league_type: league.sleeper_league_type)
                            .with_league_availability(league)
                            .best_next_week_first
                            .to_a
                            .group_by(&:position)
                            .transform_values { |players| players.first(@candidates_per_position) }
    end

    def any_candidates?
      candidates.values.any?(&:present?)
    end

    def lowest_points
      teams.last&.points.to_f
    end

    # The context handed to the model for one team.
    def context_for(roster)
      team = team_for(roster)
      raise ArgumentError, "roster #{roster.id} is not in this league" if team.nil?

      {
        league: league_context,
        team: team_context(team),
        rivals: teams.reject { |other| other.roster.id == roster.id }.map { |other| rival_context(other) },
        waiver_candidates: candidate_context
      }
    end

    private

    def league_context
      {
        name: league.display_name,
        format: league.guillotine? ? "guillotine" : "standard",
        week: week,
        teams_remaining: teams.size,
        starting_lineup: league.roster_positions,
        bench_slots: Array(league.roster_positions).count("BN"),
        season_faab_budget: league.waiver_budget,
        waiver_processes_on: waiver_processes_on&.to_date&.iso8601,
        waiver_pool: {
          on_waivers_now: candidates.values.sum(&:size),
          released_when_a_team_is_chopped: Array(league.roster_positions).size,
          chops_remaining: [ teams.size - 1, 0 ].max
        },
        scoring_note: "Projected points below are already scored with this league's own settings.",
        recent_bids: league_bid_history
      }
    end

    # What claims have actually cost in this league, winning and losing.
    # Without it the model has no anchor and invents a price scale; with it
    # the scale is this league's own.
    def league_bid_history
      past_actual_claims.first(LEAGUE_BID_HISTORY).map do |claim|
        { week: claim.week, team: claim.roster.name, player: claim.add_player.name,
          position: claim.add_player.position, amount: claim.amount,
          result: claim.won? ? "won" : "lost" }
      end
    end

    def team_context(team)
      {
        name: team.roster.name,
        manager: team.roster.team&.manager&.name,
        record: team.roster.record,
        faab_remaining: team.faab_remaining,
        faab_spent: team.roster.waiver_budget_used,
        projected_points: team.points,
        rank_by_projected_points: team.rank,
        points_above_lowest: (team.points - lowest_points).round(2),
        starters: team.lineup.starters.map { |slot| slot_context(slot) },
        bench: team.lineup.bench.map { |player| player_context(player) },
        upcoming_byes: upcoming_byes(team),
        bidding_history: bidding_history(team.roster)
      }
    end

    # The weeks ahead where the NFL schedule takes players off this roster.
    #
    # A player on bye scores nothing, and there is no free replacement for
    # him: the slot has to be filled from waivers, and everyone else short at
    # that position is bidding for the same body. A manager who can see three
    # starters going dark in two weeks pays up now, while the player is still
    # in the pool. Without this the model sees one week's projection and
    # cannot tell a starter who will be there from one who will not.
    def upcoming_byes(team)
      starter_ids = team.lineup.starter_ids
      by_week = (roster_players[team.roster.id] || []).group_by { |player| bye_week_for(player) }
      by_week.delete(nil)

      by_week.keys.select { |bye| bye >= week }.sort.map do |bye|
        out = by_week[bye]
        starters = out.select { |player| starter_ids.include?(player.id) }

        {
          week: bye,
          weeks_away: bye - week,
          starters_out: starters.size,
          # What those starters are worth in a week they actually play, which
          # is the size of the hole the bye opens.
          starter_points_out: starters.sum { |player| points_for(player) }.round(2),
          players: out.map { |player| bye_player_context(player, starter: starter_ids.include?(player.id)) }
        }
      end
    end

    def bye_player_context(player, starter:)
      {
        name: player.name,
        position: player.position,
        nfl_team: player.nfl_team,
        starter: starter,
        projected_when_playing: points_for(player)
      }
    end

    # This manager's own record: what they have bid, whether it landed, and
    # where our prediction sat. The deviations are the useful part -- a team
    # we have consistently under-read is one to bid up.
    def bidding_history(roster)
      claims = (past_actual_claims_by_roster[roster.id] || []).first(TEAM_BID_HISTORY)
      return { claims_made: 0, note: "No waiver claims from this team yet." } if claims.empty?

      won = claims.select(&:won?)
      deviations = claims.filter_map { |claim| claim.outcome_ratio&.to_f }

      {
        claims_made: claims.size,
        claims_won: won.size,
        total_spent: won.sum(&:amount),
        largest_bid: claims.map(&:amount).max,
        median_bid: median(claims.map(&:amount)),
        median_prediction_deviation: (median(deviations).round(3) if deviations.any?),
        claims: claims.map { |claim| past_claim_context(claim) }
      }
    end

    def past_claim_context(claim)
      {
        week: claim.week,
        player: claim.add_player.name,
        position: claim.add_player.position,
        actual_bid: claim.amount,
        result: claim.won? ? "won" : "lost",
        we_predicted: claim.predicted_amount,
        our_error: claim.outcome_ratio&.to_f,
        match: claim.outcome
      }.compact
    end

    def median(values)
      return nil if values.empty?

      sorted = values.sort
      middle = sorted.size / 2
      sorted.size.odd? ? sorted[middle] : ((sorted[middle - 1] + sorted[middle]) / 2.0)
    end

    def rival_context(team)
      {
        name: team.roster.name,
        faab_remaining: team.faab_remaining,
        projected_points: team.points,
        rank_by_projected_points: team.rank,
        claims_made: (past_actual_claims_by_roster[team.roster.id] || []).size,
        largest_bid_so_far: (past_actual_claims_by_roster[team.roster.id] || []).map(&:amount).max,
        # Who else is about to be short a starter, and therefore bidding for
        # the same cover. Counts only, week => starters off.
        starters_on_bye: starters_on_bye(team)
      }
    end

    def starters_on_bye(team)
      starter_ids = team.lineup.starter_ids

      (roster_players[team.roster.id] || []).each_with_object(Hash.new(0)) do |player, counts|
        bye = bye_week_for(player)
        next if bye.nil? || bye < week || starter_ids.exclude?(player.id)

        counts[bye] += 1
      end.sort.to_h.transform_keys(&:to_s)
    end

    def candidate_context
      candidates.transform_values do |players|
        players.map do |player|
          {
            player_id: player.sleeper_player_id,
            name: player.name,
            position: player.position,
            nfl_team: player.nfl_team,
            projected_next_week: player.next_week_points,
            projected_rest_of_season: player.rest_of_season_points,
            rostered_pct: player.owned_pct,
            started_pct: player.started_pct,
            injury_status: player.injury_status,
            bye_week: bye_week_for(player),
            waiver_clears_at: player.waiver_clears_at&.iso8601
          }
        end
      end
    end

    def slot_context(slot)
      { slot: slot.label }.merge(slot.player ? player_context(slot.player) : { name: nil, projected_next_week: 0.0 })
    end

    def player_context(player)
      {
        player_id: player.sleeper_player_id,
        name: player.name,
        position: player.position,
        nfl_team: player.nfl_team,
        projected_next_week: points_for(player),
        injury_status: player.injury_status,
        bye_week: bye_week_for(player)
      }
    end

    # nfl_team => the week that team is off. One query for the whole league,
    # shared by every team's context.
    def bye_weeks
      @bye_weeks ||= PlayerProjection.bye_weeks(season: league.season)
    end

    def bye_week_for(player)
      bye_weeks[player.nfl_team]
    end

    # Claims from weeks already processed, newest and dearest first. Strictly
    # earlier than the week being predicted: this week's claims have not been
    # submitted yet, and feeding them back would be handing over the answer.
    def past_actual_claims
      @past_actual_claims ||= league.actual_waiver_claims
                                    .where(week: ...week)
                                    .includes(:add_player, :roster, :waiver_claim)
                                    .order(week: :desc, amount: :desc)
                                    .to_a
    end

    def past_actual_claims_by_roster
      @past_actual_claims_by_roster ||= past_actual_claims.group_by(&:roster_id)
    end

    # Rostered players, keyed by roster, each carrying this league's scoring.
    def roster_players
      @roster_players ||= league.rosters.includes(:players)
                                .each_with_object({}) { |roster, out| out[roster.id] = roster.players.to_a }
    end

    def projections
      @projections ||= league.league_projections.for_season(league.season).index_by(&:player_id)
    end

    def points_for(player)
      projections[player.id]&.next_week_points.to_f
    end

    def ownership_week
      @ownership_week ||= PlayerOwnership.latest_week(season: league.season,
                                                     league_type: league.sleeper_league_type)
    end

    # The soonest a candidate actually becomes claimable.
    def waiver_processes_on
      @waiver_processes_on ||= candidates.values.flatten.filter_map(&:waiver_clears_at).min
    end
  end
end

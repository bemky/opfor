module SleeperSync
  # Pulls the waiver claims a league actually submitted, once the waiver run
  # has processed them.
  #
  # Sleeper returns losing claims alongside winning ones, and both are kept:
  # a failed bid is the counterfactual that says what it took to win.
  # Free-agent pickups are ignored -- they cost nothing and there was no bid
  # to predict.
  class WaiverTransactionSync
    WAIVER = "waiver".freeze

    attr_reader :client

    def initialize(client: SleeperSync.client)
      @client = client
    end

    # Returns the number of claim rows written for the week.
    def call(league, week)
      payload = client.league_transactions(league.sleeper_league_id, week)
      return 0 if payload.blank?

      rosters = league.rosters.index_by(&:sleeper_roster_id)
      players = Player.pluck(:sleeper_player_id, :id).to_h

      payload.select { |tx| tx["type"] == WAIVER }
             .sum { |tx| store(league, week, tx, rosters, players) }
    end

    # Every week up to and including the current one.
    def backfill(league, through_week:)
      (1..through_week).sum { |week| call(league, week) }
    end

    private

    # A waiver transaction normally adds one player, but the shape is a hash,
    # so each add becomes its own claim row.
    def store(league, week, transaction, rosters, players)
      adds = transaction["adds"] || {}
      drops = transaction["drops"] || {}
      settings = transaction["settings"] || {}

      adds.sum do |sleeper_player_id, sleeper_roster_id|
        roster = rosters[sleeper_roster_id]
        add_player_id = players[sleeper_player_id.to_s]
        next 0 if roster.nil? || add_player_id.nil?

        claim = ActualWaiverClaim.find_or_initialize_by(
          sleeper_transaction_id: transaction["transaction_id"], add_player_id: add_player_id
        )
        # A claim that already matched a prediction keeps that link; only the
        # facts Sleeper owns are refreshed.
        claim.assign_attributes(
          league: league, roster: roster, week: week,
          drop_player_id: drop_for(drops, sleeper_roster_id, players),
          amount: settings["waiver_bid"].to_i,
          status: transaction["status"],
          sequence: settings["seq"],
          submitted_at: epoch_ms(transaction["created"]),
          processed_at: epoch_ms(transaction["status_updated"])
        )
        claim.save!
        1
      end
    end

    # The drop that accompanied this roster's add in the same transaction.
    def drop_for(drops, sleeper_roster_id, players)
      sleeper_player_id, = drops.find { |_, roster_id| roster_id == sleeper_roster_id }
      players[sleeper_player_id.to_s]
    end

    def epoch_ms(value)
      return nil if value.blank?

      Time.zone.at(value.to_i / 1000.0)
    end
  end
end

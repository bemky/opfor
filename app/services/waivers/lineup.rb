module Waivers
  # Fills a league's starting slots with the best available players, so a
  # roster can be scored as the manager would actually field it.
  #
  # Greedy: dedicated slots first, taking the best player at each position,
  # then flex slots from whatever is left. That is optimal for the slot
  # shapes fantasy football actually uses, where flex eligibility is a
  # superset of the dedicated slots it competes with.
  class Lineup
    Slot = Struct.new(:label, :player, :points, keyword_init: true)

    Result = Struct.new(:starters, :bench, :points, keyword_init: true) do
      def starter_ids
        starters.filter_map { |slot| slot.player&.id }
      end
    end

    # +players+ is any enumerable of Player rows carrying #next_week_points.
    def self.optimal(players, roster_positions, points: ->(player) { player.next_week_points.to_f })
      new(players, roster_positions, points).call
    end

    def initialize(players, roster_positions, points)
      @players = players.to_a
      @slots = Array(roster_positions) - League::NON_PLAYING_SLOTS
      @points = points
    end

    def call
      remaining = @players.sort_by { |player| -@points.call(player) }
      dedicated, flex = @slots.partition { |slot| League::FLEX_SLOTS[slot].nil? }

      starters = (dedicated + flex).map do |slot|
        eligible = League::FLEX_SLOTS[slot] || [ slot ]
        pick = remaining.find { |player| eligible.include?(player.position) }
        remaining.delete(pick) if pick

        Slot.new(label: slot, player: pick, points: pick ? @points.call(pick) : 0.0)
      end

      Result.new(starters: starters, bench: remaining,
                 points: starters.sum(&:points).round(2))
    end
  end
end

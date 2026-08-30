module ApplicationHelper
  # Sleeper's own position colours, so a row reads the same way it does in
  # their app.
  POSITION_COLORS = {
    "QB" => "#f8296d",
    "RB" => "#36ceb8",
    "WR" => "#58a7ff",
    "TE" => "#faae58",
    "K" => "#bd66ff",
    "DEF" => "#7988a1",
    "DL" => "#ff7b7b",
    "LB" => "#94d13d",
    "DB" => "#ffcd3c"
  }.freeze

  # Unrostered players are either on waivers (a claim costs a sealed FAAB
  # bid) or free agents (first come, and free). The waiver clear time is what
  # tells them apart.
  def availability_badge(player)
    return tag.span("Free agent", class: "tag") unless player.on_waivers?

    safe_join([
      tag.span("Waivers", class: "tag waivers",
               title: "Clears #{l(player.waiver_clears_at, format: :short)}"),
      tag.span("in #{distance_of_time_in_words_to_now(player.waiver_clears_at)}",
               class: "muted nowrap")
    ], " ")
  end

  # What a team really bid, against what we predicted. The deviation is the
  # number worth reading: +0.1 means the real bid came in ten percent over
  # our guess.
  def actual_outcome(actual)
    return tag.span("—", class: "muted") if actual.nil?

    parts = [ tag.span("$#{actual.amount}", class: "faab") ]
    parts << tag.span(actual.won? ? "won" : "lost",
                      class: "tag#{' injury' if actual.lost?}")
    if actual.outcome_ratio
      ratio = actual.outcome_ratio.to_f
      parts << tag.span(number_to_percentage(ratio * 100, precision: 0, format: "%n%"),
                        class: "muted nowrap",
                        title: "Predicted $#{actual.predicted_amount}")
    end
    parts << tag.span(actual.outcome, class: "tag") if actual.outcome == ActualWaiverClaim::PARTIAL

    safe_join(parts, " ")
  end

  # Where one team stands in a prediction run. "No bid" is a real answer, not
  # a missing one, so it reads differently from a team still queued.
  def prediction_status(team)
    case team.status
    when "pending" then tag.span("queued", class: "tag")
    when "running" then tag.span("predicting…", class: "tag waivers")
    when "failed"  then tag.span("failed", class: "tag injury")
    else
      team.claims_count.positive? ? tag.span("bid", class: "tag") : tag.span("no bid", class: "tag")
    end
  end

  # Speech bubble: "what was said to the model".
  def prompt_icon
    tag.svg(viewBox: "0 0 16 16", width: 15, height: 15, fill: "none",
            stroke: "currentColor", "stroke-width": 1.4, "aria-hidden": true) do
      tag.path(d: "M2 4.2A1.7 1.7 0 0 1 3.7 2.5h8.6A1.7 1.7 0 0 1 14 4.2v5.1a1.7 1.7 0 0 1-1.7 1.7H6.4L3.2 13.5v-2.5h-.5A1.7 1.7 0 0 1 2 9.3z",
               "stroke-linejoin": "round")
    end
  end

  def position_badge(position)
    label = position.to_s.upcase
    return tag.span("—", class: "muted") if label.blank?

    color = POSITION_COLORS[label]
    tag.span(label,
             class: "pos-badge#{" unknown" unless color}",
             style: ("--pos-color: #{color}" if color))
  end
end

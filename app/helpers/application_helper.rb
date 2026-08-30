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

  def position_badge(position)
    label = position.to_s.upcase
    return tag.span("—", class: "muted") if label.blank?

    color = POSITION_COLORS[label]
    tag.span(label,
             class: "pos-badge#{" unknown" unless color}",
             style: ("--pos-color: #{color}" if color))
  end
end

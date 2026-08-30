# Opfor

Opfor pulls a Sleeper fantasy football league into a local database and predicts how
each team will bid on the waiver wire with their FAAB budget.

It is built against a **guillotine** league: no head-to-head matchups, and every week the
lowest-scoring team is eliminated and its whole roster released onto waivers. That shapes
the whole model — the objective is survival rather than margin, and a dollar is worth
more next week (better pool, fewer bidders) while being worth nothing at all to a manager
who gets chopped first.

Everything comes from Sleeper's public API. No authentication, no account linking —
you type a username.

## Getting started

```sh
bundle install
bin/rails db:prepare
bin/rails server -p 4000 -b 0.0.0.0
```

Visit http://localhost:4000, enter a Sleeper username, and the leagues import.

Predictions need a Gemini API key at `gemini.api_key` in Rails credentials
(`bin/rails credentials:edit`).

## What it does

**Sync.** Leagues, teams, rosters, the global player pool, weekly and season projections,
Sleeper-wide roster%/start%, trending adds, per-league waiver state, and the claims a
league actually submitted.

**Rank.** The free-agent board orders unrostered players by projected points (next week
or rest of season), roster %, started %, or trending adds — filtered to the positions the
league actually starts, and scored in the league's own settings rather than a generic PPR
total.

**Predict.** One model call per team produces the claims that team is expected to submit:
player, bid, drop, priority. Answers are validated against the situation before being
stored, and scored against reality once waivers process.

## Pages

| Route | Shows |
|---|---|
| `/` | Username form; remembers you in the session, with Log out |
| `/managers/:id` | A manager's leagues |
| `/leagues/:id` | League overview: waiver settings, starting lineup, counts |
| `/leagues/:id/teams` | Standings, FAAB remaining and spent |
| `/leagues/:id/free_agents` | The waiver board, filterable and sortable, paginated |
| `/leagues/:id/waiver_claims` | Predicted bids, every team's status, actual outcomes |
| `…/waiver_claims/context/:roster_id` | Exactly what one team's prediction was built from |

## Rake tasks

```sh
bin/rails "sleeper:import[username,season]"        # leagues, teams, rosters
bin/rails "sleeper:projections[2026,1]"            # weekly + season projections (heavy)
bin/rails "sleeper:ownership[2026,1]"              # roster% / start% snapshot
bin/rails "sleeper:ownership_history[2025,0]"      # backfill a completed season
bin/rails sleeper:trends                           # trending adds/drops
bin/rails "sleeper:refresh_league[league_id]"      # one league, everything

bin/rails "waivers:predict[league_id,week]"        # predict every team, inline
bin/rails "waivers:actual[league_id]"              # pull the claims really submitted
bin/rails "waivers:context[league_id,roster_id]"   # print a prompt without spending a call
```

## Four Sleeper API surfaces

Only the first is documented. The rest were found by reading the web app; each lives in
its own client so an upstream break is contained.

| Client | Host | Carries |
|---|---|---|
| `Sleeper::Client` | `api.sleeper.app/v1` | Users, leagues, rosters, transactions, players, trending |
| `Sleeper::Projections` | `api.sleeper.app` | Weekly and season projections, actual stats |
| `Sleeper::Research` | `api.sleeper.com` | Roster % and start % |
| `Sleeper::Graph` | `sleeper.app/graphql` | Per-league player state, above all `waiver_clears_at` |

### League scoring

Sleeper has no league-scored projection endpoint — a `league_id` param is accepted and
ignored. What it returns is the raw stat line, whose keys line up exactly with a league's
`scoring_settings`, so a league's points are the dot product of the two. `LeagueScoring`
does that, and `test/models/league_scoring_test.rb` pins it against a real custom
league's numbers to the rounding digit. If Sleeper renames a stat key, that test is what
tells you.

### Waivers versus free agents

Unrostered players are not interchangeable. One still clearing waivers costs a sealed
FAAB bid; a plain free agent costs nothing and goes to whoever clicks first. Only the
former is predictable, so the model is only ever offered those.

## Predicting bids

`Waivers::Snapshot` builds a team's situation: its optimal lineup and projected points,
its rank and cushion above the floor, FAAB remaining, every rival's budget and spending
record, the waiver-eligible candidates at each position, and the league's own bid
history. `Waivers::Prompt` wraps that in the guillotine objective. `Waivers::Predictor`
sends it and validates what comes back.

Nothing downstream trusts the model. Unknown players, players not actually on waivers,
bids past the budget, a second bid on the same player, drops the team does not own,
duplicate priorities and non-ISO dates are all discarded or corrected rather than stored.
The budget binds across the whole set, since sealed bids all charge if they land.

Each team is predicted by its own job, so a league finishes in whatever concurrency the
queue allows and a single team can be re-predicted without redoing the rest.
`WaiverPredictionTeam` holds each team's status, results and the verbatim prompt;
`WaiverPredictionRun` is the roll-up, and the board only ever reads a *finished* run.

### Scoring predictions against reality

`ActualWaiverClaim` is what a manager really submitted. Sleeper returns losing claims as
well as winning ones, and both are kept — a failed bid is the counterfactual that says
what it took to win.

Each is matched to a prediction for the same team, week and added player. A matching drop
makes it `exact`, a different drop `partial`, and `outcome_ratio` is the signed share by
which the real bid beat ours (predicted $100, actual $110 → `0.1`). Those results feed
back into later predictions as a price anchor.

## The model

`Gemini::Client`, keyed from `Rails.application.credentials.gemini.api_key`. The claim
schema is sent as Gemini's `responseSchema`, so the model is constrained to emit
conforming JSON rather than merely asked to.

`Claude::Cli` implements the same `#complete(prompt:, system:, schema:)` and shells out
to the Claude Code binary — no API key, but it re-sends Claude Code's own system prompt
on every call. Swap either in with `Waivers.client=`.

Gemini reports token counts, not cost. Dollars are estimated from
`ESTIMATED_PRICES_USD_PER_MILLION`; a model with no entry reports tokens and "cost
unknown" rather than an invented figure.

## Layout

```
app/models/          League, Roster, Player, projections, ownership, claims, runs
app/services/sleeper_sync/   API payloads → local records, all idempotent
app/services/waivers/        Snapshot, Prompt, Predictor, Lineup
app/jobs/            One job per team, plus the launcher
lib/sleeper/         Four API clients
lib/gemini/, lib/claude/     Model adapters
```

## Testing

```sh
bin/rails test
bundle exec rubocop
```

286 tests, no network. Every external client has a stub (`test/support/stub_*.rb`), and
payload fixtures are copied from real API responses rather than invented.

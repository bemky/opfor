# Opfor

Opfor pulls a Sleeper fantasy football league into a local database and — the eventual
goal — predicts how each team in that league will bid on the waiver wire with their FAAB
budget.

Data comes from the public, read-only [Sleeper API](https://docs.sleeper.com/). No
authentication is required; everything is keyed off a Sleeper username.

## Status

Syncing leagues, teams, rosters, players, projections and Sleeper-wide ownership;
ranking the free-agent pool by projected points (next week or rest of season), roster %,
started % or trending adds; and predicting each team's waiver claims with an LLM.

### Predicting bids

`rake 'waivers:predict[league_id]'` builds a per-team situation — lineup, projected
points, league rank, FAAB remaining, every rival's budget, and the waiver-eligible
candidates at each position — and asks Claude what that manager will claim. Answers are
validated against the situation before being stored: unknown players, bids past the
budget, duplicate priorities and drops the team does not own are discarded rather than
persisted. `rake 'waivers:context[league_id,roster_id]'` prints what a team would be
given without spending a call.

Free agents are excluded on purpose. A manager who wanted one could already have taken
him for nothing, so only players still clearing waivers are biddable.

The model is reached through `Claude::Cli`, which shells out to the Claude Code binary
and needs no API key. Every invocation re-sends Claude Code's own system prompt and
tools — roughly 28k tokens of overhead on a trivial call — so an HTTP adapter against
the Anthropic API is the right move if this runs at volume. Callers only depend on
`#complete(prompt:, system:)`, so that swap is one line.

### A note on projections

Projections come from endpoints Sleeper does not document (no `/v1` prefix, no stability
guarantee), so they live in `Sleeper::Projections`, apart from the documented client.

Sleeper has no league-scored projection endpoint — a `league_id` param is accepted and
ignored. What it does return is the raw stat line, whose keys line up exactly with a
league's `scoring_settings`, so a league's points are the dot product of the two.
`LeagueScoring` does that, and `test/models/league_scoring_test.rb` pins it against a
real custom league's numbers. If Sleeper renames a stat key, that test is what tells you.

Roster % / start % come from a third undocumented host (`api.sleeper.com`), in
`Sleeper::Research`. Unlike trending adds — which only count adds *after* waivers have
processed — ownership is a level readable at the moment bids are due. The `league_type`
query param is the league's own `settings["type"]`, passed through as the Sleeper app
passes it; in practice only type 2 (dynasty) returns a distinct cohort.

## Getting started

```sh
bundle install
bin/rails db:prepare
bin/rails server
```

Then visit http://localhost:3000 and enter a Sleeper username.

## Layout

- `lib/sleeper/` — HTTP client for the Sleeper API, one method per endpoint.
- `app/models/` — `League`, `Team`, `Roster`, `Player`, and the join between them.
- `app/services/` — sync services that map API payloads onto local records.

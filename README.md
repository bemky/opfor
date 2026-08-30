# Opfor

Opfor pulls a Sleeper fantasy football league into a local database and — the eventual
goal — predicts how each team in that league will bid on the waiver wire with their FAAB
budget.

Data comes from the public, read-only [Sleeper API](https://docs.sleeper.com/). No
authentication is required; everything is keyed off a Sleeper username.

## Status

Syncing leagues, teams, rosters, players and projections, and ranking the free-agent
pool by projected points for next week or the rest of the season. The bid predictions
themselves are not built yet.

### A note on projections

Projections come from endpoints Sleeper does not document (no `/v1` prefix, no stability
guarantee), so they live in `Sleeper::Projections`, apart from the documented client.

Sleeper has no league-scored projection endpoint — a `league_id` param is accepted and
ignored. What it does return is the raw stat line, whose keys line up exactly with a
league's `scoring_settings`, so a league's points are the dot product of the two.
`LeagueScoring` does that, and `test/models/league_scoring_test.rb` pins it against a
real custom league's numbers. If Sleeper renames a stat key, that test is what tells you.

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

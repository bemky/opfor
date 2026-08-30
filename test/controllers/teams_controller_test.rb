require "test_helper"

class TeamsControllerTest < ActionDispatch::IntegrationTest
  setup { @league = leagues(:faab) }

  test "lists every roster with its remaining FAAB" do
    get league_teams_path(@league)

    assert_response :success
    assert_select "td", text: "Opfor"
    assert_select ".faab", text: /\$65/
  end

  test "shows the manager behind each team" do
    get league_teams_path(@league)

    assert_select "td", text: "benehmke"
    assert_select "td", text: "The Rival"
  end

  test "orders rosters by record then points" do
    get league_teams_path(@league)

    body = response.body
    assert_operator body.index("Opfor"), :<, body.index("The Rival")
  end

  test "marks the teams tab as current" do
    get league_teams_path(@league)

    assert_select "nav.tabs a.on", text: "Teams"
  end

  test "an unknown league 404s" do
    get league_teams_path("nope")

    assert_response :not_found
  end
end

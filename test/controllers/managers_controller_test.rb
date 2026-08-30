require "test_helper"

class ManagersControllerTest < ActionDispatch::IntegrationTest
  setup do
    @client = StubSleeperClient.new
    SleeperSync.client = @client
  end

  teardown { SleeperSync.client = nil }

  test "the landing page asks for a username" do
    get root_path

    assert_response :success
    assert_select "input[name=?]", "manager[username]"
  end

  test "importing a known user redirects to their leagues" do
    @client.user_payload = { "user_id" => "300000000000000001", "username" => "newcomer",
                             "display_name" => "Newcomer" }

    post managers_path, params: { manager: { username: "newcomer" } }

    assert_redirected_to manager_path("300000000000000001")
    assert Manager.exists?(sleeper_user_id: "300000000000000001")
  end

  test "an unknown username re-renders the form with an explanation" do
    @client.user_payload = nil

    post managers_path, params: { manager: { username: "nobody" } }

    assert_response :unprocessable_entity
    assert_select ".flash.alert", /no user named nobody/
  end

  test "a blank username never hits the API" do
    post managers_path, params: { manager: { username: "  " } }

    assert_response :unprocessable_entity
    assert_not @client.called?(:user)
  end

  test "a Sleeper outage is reported rather than raised" do
    def @client.user(*) = raise(Sleeper::ConnectionError, "timed out")

    post managers_path, params: { manager: { username: "newcomer" } }

    assert_response :service_unavailable
    assert_select ".flash.alert", /Could not reach Sleeper/
  end

  test "show lists the manager's leagues" do
    get manager_path(managers(:ben))

    assert_response :success
    assert_select "a", text: "The Opfor League"
  end

  test "a successful import is remembered for next time" do
    @client.user_payload = { "user_id" => "300000000000000001", "username" => "newcomer",
                             "display_name" => "Newcomer" }

    post managers_path, params: { manager: { username: "newcomer" } }

    assert_equal "300000000000000001", session[:manager_sleeper_user_id]
  end

  test "a failed lookup remembers nobody" do
    @client.user_payload = nil

    post managers_path, params: { manager: { username: "nobody" } }

    assert_nil session[:manager_sleeper_user_id]
  end

  test "root goes straight to the remembered manager's leagues" do
    @client.user_payload = { "user_id" => managers(:ben).sleeper_user_id, "username" => "benehmke" }
    post managers_path, params: { manager: { username: "benehmke" } }

    get root_path

    assert_redirected_to manager_path(managers(:ben))
  end

  test "root shows the form when nobody is remembered" do
    get root_path

    assert_response :success
    assert_select "input[name=?]", "manager[username]"
  end

  test "the header names who is remembered and offers a way out" do
    @client.user_payload = { "user_id" => managers(:ben).sleeper_user_id, "username" => "benehmke" }
    post managers_path, params: { manager: { username: "benehmke" } }

    get manager_path(managers(:ben))

    assert_select "header.site .session", /benehmke/
    assert_select "header.site .session button", text: "Log out"
  end

  test "logging out forgets the name and returns to the form" do
    @client.user_payload = { "user_id" => managers(:ben).sleeper_user_id, "username" => "benehmke" }
    post managers_path, params: { manager: { username: "benehmke" } }

    delete logout_path

    assert_redirected_to root_path
    assert_nil session[:manager_sleeper_user_id]

    follow_redirect!
    assert_select "input[name=?]", "manager[username]"
  end

  test "logging out when nobody is remembered is harmless" do
    delete logout_path

    assert_redirected_to root_path
    assert_nil flash[:notice]
  end

  test "a remembered manager who no longer exists is dropped rather than looked up forever" do
    @client.user_payload = { "user_id" => managers(:ben).sleeper_user_id, "username" => "benehmke" }
    post managers_path, params: { manager: { username: "benehmke" } }
    managers(:ben).destroy!

    get root_path

    assert_response :success
    assert_select "input[name=?]", "manager[username]"
    assert_nil session[:manager_sleeper_user_id]
  end

  test "show 404s for an unknown manager" do
    get manager_path("nope")

    assert_response :not_found
  end
end

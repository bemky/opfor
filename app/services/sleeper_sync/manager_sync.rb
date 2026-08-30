module SleeperSync
  # Resolves a Sleeper username (or user id) to a local Manager record.
  class ManagerSync
    attr_reader :client

    def initialize(client: SleeperSync.client)
      @client = client
    end

    # Returns the Manager, or nil when Sleeper does not know the name.
    def call(username_or_id)
      payload = client.user(username_or_id)
      return nil if payload.blank?

      upsert(payload)
    end

    # Used by the league sync, which already has the user payloads in hand.
    def upsert(payload)
      manager = Manager.find_or_initialize_by(sleeper_user_id: payload["user_id"])
      manager.username = payload["username"] if payload.key?("username")
      manager.display_name = payload["display_name"]
      manager.avatar = payload["avatar"]
      manager.save!
      manager
    end
  end
end

# Remembers which Sleeper manager this browser last looked up.
#
# Not authentication -- Sleeper usernames are public and nothing here is
# private. It only saves retyping the name on every visit, so "log out" means
# forget the name rather than end a privileged session.
module CurrentManager
  extend ActiveSupport::Concern

  SESSION_KEY = :manager_sleeper_user_id

  included do
    helper_method :current_manager, :signed_in?
  end

  private

  def current_manager
    return @current_manager if defined?(@current_manager)

    id = session[SESSION_KEY]
    @current_manager = id && Manager.find_by(sleeper_user_id: id)

    # The remembered manager can vanish -- a reset database, mostly. Drop the
    # stale key rather than looking them up fruitlessly on every request.
    session.delete(SESSION_KEY) if id && @current_manager.nil?

    @current_manager
  end

  def signed_in?
    current_manager.present?
  end

  def remember_manager(manager)
    session[SESSION_KEY] = manager.sleeper_user_id
  end

  def forget_manager
    session.delete(SESSION_KEY)
    @current_manager = nil
  end
end

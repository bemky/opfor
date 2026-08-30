class ManagersController < ApplicationController
  # The landing page: ask for a Sleeper username, unless we already know one.
  def new
    return redirect_to manager_path(current_manager) if signed_in?

    @manager = Manager.new
  end

  # Imports everything Sleeper knows about the username and shows the leagues.
  #
  # The import runs inline. It takes a few seconds -- and longer when the
  # player dictionary is stale -- which is fine for a single-user local app;
  # moving it to a background job is a later concern.
  def create
    username = params.require(:manager)[:username].to_s.strip

    if username.blank?
      @manager = Manager.new
      flash.now[:alert] = "Enter a Sleeper username."
      return render :new, status: :unprocessable_entity
    end

    manager = SleeperSync::Import.new.manager(username, season: params[:season].presence)

    if manager.nil?
      @manager = Manager.new(username: username)
      flash.now[:alert] = "Sleeper has no user named #{username}."
      render :new, status: :unprocessable_entity
    else
      remember_manager(manager)
      redirect_to manager_path(manager)
    end
  rescue Sleeper::Error => e
    @manager = Manager.new(username: username)
    flash.now[:alert] = "Could not reach Sleeper: #{e.message}"
    render :new, status: :service_unavailable
  end

  def show
    @manager = Manager.find_by!(sleeper_user_id: params[:sleeper_user_id])
    @leagues = @manager.leagues.order(season: :desc, name: :asc)
  end
end

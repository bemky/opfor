class SessionsController < ApplicationController
  # Forgets the remembered username so a different one can be looked up.
  def destroy
    name = current_manager&.name
    forget_manager

    redirect_to root_path,
                notice: name ? "Forgot #{name}. Enter another Sleeper username." : nil
  end
end

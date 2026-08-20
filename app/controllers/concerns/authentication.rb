module Authentication
  extend ActiveSupport::Concern

  included do
    before_action :require_authentication
    helper_method :current_user, :signed_in?
  end

  class_methods do
    def skip_auth_for(*actions)
      skip_before_action :require_authentication, only: actions
    end
  end

  private

  def require_authentication
    unless signed_in?
      redirect_to login_path, alert: "Please sign in to continue."
    end
  end

  def signed_in?
    current_user.present?
  end

  def current_user
    @current_user ||= User.find_by(id: session[:user_id]) if session[:user_id]
  end

  def sign_in(user)
    session[:user_id] = user.id
    @current_user = user
  end

  def sign_out
    session.delete(:user_id)
    @current_user = nil
  end
end

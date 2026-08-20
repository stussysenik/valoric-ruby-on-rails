class SessionsController < ApplicationController
  skip_auth_for :new, :create

  def new
    redirect_to dashboard_path if signed_in?
  end

  def create
    user = User.find_by(email: params[:email].to_s.strip.downcase)
    if user&.authenticate(params[:password])
      sign_in(user)
      redirect_to dashboard_path, welcome: true
    else
      flash.now[:alert] = "Invalid email or password."
      render :new, status: :unprocessable_entity
    end
  end

  def destroy
    sign_out
    redirect_to root_path, notice: "Signed out."
  end
end

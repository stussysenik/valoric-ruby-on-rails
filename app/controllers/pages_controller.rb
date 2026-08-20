class PagesController < ApplicationController
  skip_auth_for :home

  def home
    redirect_to dashboard_path if signed_in?
  end
end

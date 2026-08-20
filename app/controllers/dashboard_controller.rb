class DashboardController < ApplicationController
  def show
    @workspaces = current_user.workspaces.order(created_at: :desc).limit(50)
    @new_workspace = current_user.workspaces.new
  end
end

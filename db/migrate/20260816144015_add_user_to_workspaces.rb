class AddUserToWorkspaces < ActiveRecord::Migration[8.1]
  def change
    add_reference :workspaces, :user, null: true, foreign_key: true
  end
end

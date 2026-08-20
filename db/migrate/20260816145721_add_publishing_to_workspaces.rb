class AddPublishingToWorkspaces < ActiveRecord::Migration[8.1]
  def change
    add_column :workspaces, :published, :boolean, default: false
    add_column :workspaces, :published_at, :datetime
  end
end

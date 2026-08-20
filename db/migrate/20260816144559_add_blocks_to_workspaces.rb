class AddBlocksToWorkspaces < ActiveRecord::Migration[8.1]
  def change
    add_column :workspaces, :blocks, :json, default: []
  end
end

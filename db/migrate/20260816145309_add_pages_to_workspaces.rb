class AddPagesToWorkspaces < ActiveRecord::Migration[8.1]
  def change
    add_column :workspaces, :pages, :json, default: []
    add_column :workspaces, :meta_title, :string
    add_column :workspaces, :meta_description, :string
  end
end

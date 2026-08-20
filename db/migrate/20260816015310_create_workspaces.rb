class CreateWorkspaces < ActiveRecord::Migration[8.1]
  def change
    create_table :workspaces do |t|
      t.string :name
      t.string :token_digest
      t.integer :max_capacity
      t.string :headline
      t.string :body_text
      t.string :target

      t.timestamps
    end
    add_index :workspaces, :name
  end
end

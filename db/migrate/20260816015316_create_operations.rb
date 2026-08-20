class CreateOperations < ActiveRecord::Migration[8.1]
  def change
    create_table :operations do |t|
      t.references :workspace, null: false, foreign_key: true
      t.integer :seq
      t.string :actor
      t.string :kind
      t.string :node
      t.text :payload

      t.timestamps
    end
  end
end

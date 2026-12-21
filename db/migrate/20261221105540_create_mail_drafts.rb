class CreateMailDrafts < ActiveRecord::Migration[8.0]
  def change
    create_mail_drafts
    add_index :mail_drafts, [:account_id, :code], unique: true
    add_index :mail_drafts, [:account_id, :created_at]
    add_index :mail_drafts, [:account_id, :source_key]
  end

  private

  def create_mail_drafts
    create_table :mail_drafts do |t|
      t.references :account, null: false, index: false
      t.references :conversation, null: false, index: true
      t.references :decided_by, index: false
      t.string :code, null: false
      t.string :kind, null: false
      t.integer :status, null: false, default: 0
      t.string :to_email, null: false
      t.string :subject, null: false
      t.text :message
      t.string :customer_name
      t.string :estimate_headline
      t.text :rendered_html, :rendered_text
      t.string :source_key
      t.datetime :decided_at
      t.string :provider_message_id
      t.text :error
      t.timestamps
    end
  end
end

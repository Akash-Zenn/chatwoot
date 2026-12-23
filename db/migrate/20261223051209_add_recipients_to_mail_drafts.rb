# Lets a rep copy other people on a draft (CC/BCC) before it goes out. Files they add are
# Active Storage attachments (MailDraft#files), so they need no column.
class AddRecipientsToMailDrafts < ActiveRecord::Migration[8.0]
  def change
    add_column :mail_drafts, :cc_emails, :string, array: true, null: false, default: []
    add_column :mail_drafts, :bcc_emails, :string, array: true, null: false, default: []
  end
end

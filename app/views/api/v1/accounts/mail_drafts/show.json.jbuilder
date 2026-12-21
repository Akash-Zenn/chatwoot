json.payload do
  json.partial! 'api/v1/accounts/mail_drafts/mail_draft', mail_draft: @mail_draft
end

json.payload do
  json.array! @mail_drafts, partial: 'api/v1/accounts/mail_drafts/mail_draft', as: :mail_draft
end

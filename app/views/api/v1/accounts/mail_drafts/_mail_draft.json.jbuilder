json.id mail_draft.id
json.code mail_draft.code
json.kind mail_draft.kind
json.status mail_draft.status
json.to_email mail_draft.to_email
json.cc_emails mail_draft.cc_emails
json.bcc_emails mail_draft.bcc_emails
json.subject mail_draft.subject
json.message mail_draft.message
json.estimate_headline mail_draft.estimate_headline
json.has_pdf mail_draft.pdf.attached?
json.pdf do
  if mail_draft.pdf.attached?
    json.filename mail_draft.pdf.filename.to_s
    json.byte_size mail_draft.pdf.byte_size
    json.file_url rails_blob_url(mail_draft.pdf)
  else
    json.nil!
  end
end
json.files mail_draft.files do |file|
  json.signed_id file.signed_id
  json.filename file.filename.to_s
  json.content_type file.content_type
  json.byte_size file.byte_size
  json.file_url rails_blob_url(file)
end
json.customer_name mail_draft.customer_name.presence || mail_draft.conversation.contact&.name
json.error mail_draft.error
json.created_at mail_draft.created_at.to_i
json.decided_at mail_draft.decided_at&.to_i
json.decided_by_name mail_draft.decided_by&.available_name
json.mine mail_draft.conversation.assignee_id == current_user.id
json.conversation do
  json.id mail_draft.conversation.display_id
  json.inbox_name mail_draft.conversation.inbox.name
  json.assignee_name mail_draft.conversation.assignee&.available_name
end

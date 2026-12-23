# Turns Chatwoot records into the plain Hashes the MCP tools return. Conversations are named by
# their display id (the number people see in the dashboard) and carry a link to open them.
class Mcp::Serializer
  include Rails.application.routes.url_helpers

  # Longer message texts are cut, so one long email can't crowd out the rest of a conversation.
  MESSAGE_TEXT_LIMIT = 4000

  def conversation(conversation)
    {
      id: conversation.display_id,
      status: conversation.status,
      priority: conversation.priority,
      inbox: conversation.inbox.name,
      contact: conversation.contact && contact_reference(conversation.contact),
      assignee: conversation.assignee&.available_name,
      team: conversation.team&.name,
      labels: conversation.cached_label_list_array,
      url: app_account_conversation_url(account_id: conversation.account_id, id: conversation.display_id)
    }.merge(conversation_times(conversation))
  end

  def conversation_details(conversation)
    conversation(conversation).merge(
      custom_attributes: conversation.custom_attributes,
      additional_attributes: conversation.additional_attributes
    )
  end

  def message(message)
    {
      id: message.id,
      type: message_type(message),
      sender: sender_name(message),
      content: message.content.to_s.truncate(MESSAGE_TEXT_LIMIT),
      attachments: message.attachments.map { |attachment| attachment.file&.filename.to_s.presence || attachment.file_type },
      created_at: time(message.created_at)
    }
  end

  def contact(contact)
    contact_reference(contact).merge(
      phone_number: contact.phone_number,
      identifier: contact.identifier,
      company: contact.additional_attributes&.dig('company_name'),
      location: contact.location.presence,
      custom_attributes: contact.custom_attributes,
      created_at: time(contact.created_at),
      last_activity_at: time(contact.last_activity_at)
    )
  end

  def contact_reference(contact)
    { id: contact.id, name: contact.name.presence, email: contact.email }
  end

  def mail_draft(draft)
    {
      id: draft.id,
      code: draft.code,
      kind: draft.kind,
      status: draft.status,
      to_email: draft.to_email,
      cc_emails: draft.cc_emails,
      bcc_emails: draft.bcc_emails,
      subject: draft.subject,
      customer_name: draft.customer_name.presence || draft.conversation.contact&.name,
      estimate_headline: draft.estimate_headline,
      error: draft.error,
      created_at: time(draft.created_at),
      decided_at: time(draft.decided_at),
      decided_by: draft.decided_by&.available_name,
      conversation_id: draft.conversation.display_id
    }
  end

  def mail_draft_details(draft)
    mail_draft(draft).merge(
      message: draft.message,
      email_text: draft.estimate? ? draft.rendered_text.to_s.truncate(MESSAGE_TEXT_LIMIT) : nil,
      pdf: draft.pdf.attached? ? draft.pdf.filename.to_s : nil,
      files: draft.files.map { |file| file.filename.to_s }
    )
  end

  private

  def conversation_times(conversation)
    {
      created_at: time(conversation.created_at),
      last_activity_at: time(conversation.last_activity_at),
      waiting_since: time(conversation.waiting_since),
      first_reply_at: time(conversation.first_reply_created_at),
      snoozed_until: time(conversation.snoozed_until)
    }
  end

  def message_type(message)
    return 'private_note' if message.private?

    message.message_type
  end

  def sender_name(message)
    sender = message.sender
    return if sender.nil?
    return sender.available_name if sender.respond_to?(:available_name)

    sender.name
  end

  def time(value)
    value&.iso8601
  end
end

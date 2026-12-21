# Private notes the Mail feature leaves in a draft's conversation: the team sees them, the customer
# never does. They have no sender, so MailDraftsListener never mistakes them for a rep's command.
class MailDrafts::NoteService
  pattr_initialize [:conversation!]

  def post(content)
    conversation.messages.create!(
      account_id: conversation.account_id,
      inbox_id: conversation.inbox_id,
      message_type: :outgoing,
      private: true,
      content: content
    )
  end
end

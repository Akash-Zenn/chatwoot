# Drops a waiting draft: the customer gets nothing.
class MailDrafts::DiscardService
  pattr_initialize [:mail_draft!, :user!]

  def perform
    mail_draft.with_lock do
      raise MailDrafts::DeliverService::NotPendingError, "This email isn't waiting any more." unless mail_draft.pending?

      mail_draft.update!(status: :discarded, decided_by: user, decided_at: Time.current)
    end

    MailDrafts::NoteService.new(conversation: mail_draft.conversation)
                           .post("#{user.available_name} discarded `#{mail_draft.code}`: the customer gets no email.")
    mail_draft
  end
end

# Sends a waiting draft, with a rep's last edits, and records who sent it. The draft is claimed
# before it is sent, so two approvals at once send it once. A refused address marks it failed; any
# other failure leaves it waiting, with the error, to be tried again.
class MailDrafts::DeliverService
  class NotPendingError < StandardError; end

  pattr_initialize [:mail_draft!, :user!, { edits: {} }]

  def perform
    claim!
    deliver!
    after_sent
    mail_draft
  end

  private

  def claim!
    mail_draft.with_lock do
      raise NotPendingError, "This email isn't waiting any more." unless mail_draft.pending?

      mail_draft.update!(edits.merge(status: :sending, decided_by: user, decided_at: Time.current, error: nil))
    end
  end

  def deliver!
    email = MailDrafts::EmailBuilder.new(mail_draft: mail_draft).build
    provider_id = MailDrafts::ResendClient.new.deliver(to: mail_draft.to_email, email: email, idempotency_key: "mail-draft-#{mail_draft.id}")
    mail_draft.update!(status: :sent, provider_message_id: provider_id)
  rescue MailDrafts::ResendClient::NotConfiguredError, MailDrafts::ResendClient::DeliveryError => e
    refused = e.is_a?(MailDrafts::ResendClient::DeliveryError) && e.refused?
    mail_draft.update!(status: refused ? :failed : :pending, error: e.message)
    raise
  end

  def after_sent
    mail_draft.conversation.add_labels(['estimate-sent']) if mail_draft.estimate?
    MailDrafts::NoteService.new(conversation: mail_draft.conversation)
                           .post("#{user.available_name} sent `#{mail_draft.code}` to #{mail_draft.to_email}.")
  end
end

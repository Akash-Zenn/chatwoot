# A rep's private note that sends or drops a draft in its conversation:
#
#   /send               send the only waiting email
#   /send <code>        send this one (needed when more than one is waiting)
#   /send <code>        …with new text on the lines below: replaces a follow-up's message first
#   /discard [<code>]   drop it
#
# The outcome is answered with another private note.
class MailDrafts::NoteCommandService
  COMMAND = %r{\A/(send|discard)(?:[ \t]+([a-z0-9]{3,12}))?[ \t]*(?:\n(.*))?\z}im

  pattr_initialize [:message!]

  def self.command?(message)
    message.private? && message.sender.is_a?(User) && COMMAND.match?(message.content.to_s.strip)
  end

  def perform
    return unless self.class.command?(message)

    draft = target_draft
    return if draft.nil?

    action == 'discard' ? MailDrafts::DiscardService.new(mail_draft: draft, user: message.sender).perform : deliver(draft)
  rescue MailDrafts::DeliverService::NotPendingError, ActiveRecord::RecordInvalid, MailDrafts::ResendClient::NotConfiguredError,
         MailDrafts::ResendClient::DeliveryError => e
    reply("Couldn't #{action} that email: #{e.message}")
  end

  private

  def match
    @match ||= COMMAND.match(message.content.to_s.strip)
  end

  def action
    match[1].downcase
  end

  def code
    match[2]&.downcase
  end

  def new_message
    match[3]&.strip.presence
  end

  def deliver(draft)
    edits = new_message ? { message: new_message } : {}
    MailDrafts::DeliverService.new(mail_draft: draft, user: message.sender, edits: edits).perform
  end

  def target_draft
    waiting = message.conversation.mail_drafts.pending.order(:created_at)
    waiting = waiting.where(code: code) if code
    return reply(no_draft_text) if waiting.none?
    return reply(ambiguous_text(waiting)) if waiting.many?

    waiting.first
  end

  def no_draft_text
    code ? "No email `#{code}` is waiting in this conversation." : 'No email is waiting in this conversation.'
  end

  def ambiguous_text(waiting)
    list = waiting.map { |draft| "`#{draft.code}` (#{draft.subject})" }.join(', ')
    "#{waiting.size} emails are waiting here: say which one, e.g. `/#{action} #{waiting.first.code}`. Waiting: #{list}."
  end

  # Posts the note and returns nil, so callers can `return reply(...)`.
  def reply(text)
    MailDrafts::NoteService.new(conversation: message.conversation).post(text)
    nil
  end
end

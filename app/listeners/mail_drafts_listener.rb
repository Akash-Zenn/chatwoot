# Carries out a rep's /send or /discard private note for an email draft (MailDrafts::NoteCommandService).
class MailDraftsListener < BaseListener
  def message_created(event)
    message = extract_message_and_account(event)[0]
    return unless MailDrafts::NoteCommandService.command?(message)

    MailDrafts::NoteCommandService.new(message: message).perform
  end
end

# Sends a waiting email from the Mail page to the customer, as the token's team member, the way
# the Mail page's Send button does (MailDrafts::DeliverService), optionally after editing it.
class Mcp::Tools::SendMailDraft < Mcp::Tools::BaseTool
  tool name: 'send_mail_draft',
       title: 'Send mail draft',
       description: 'Sends an email waiting on Chatwoot\'s Mail page to the customer, as the token\'s team member. Optionally ' \
                    'changes its subject, or the text of a follow-up (kind chat), first. Read it with get_mail_draft before sending.',
       input_schema: {
         type: 'object',
         properties: {
           id: { type: 'integer', minimum: 1, description: 'The email\'s id.' },
           code: { type: 'string', description: 'The email\'s code, e.g. "k7m2q".' },
           subject: { type: 'string', minLength: MailDraft::SUBJECT_LENGTH.min, maxLength: MailDraft::SUBJECT_LENGTH.max },
           message: { type: 'string', maxLength: MailDraft::MESSAGE_MAX_LENGTH, description: 'New text, for a follow-up only.' }
         },
         additionalProperties: false
       }
  writes open_world: true

  def perform
    draft = find_visible_mail_draft
    MailDrafts::DeliverService.new(mail_draft: draft, user: user, edits: edits(draft)).perform
    serializer.mail_draft(draft.reload)
  rescue MailDrafts::DeliverService::NotPendingError, MailDrafts::ResendClient::NotConfiguredError,
         MailDrafts::ResendClient::DeliveryError, ActiveRecord::RecordInvalid => e
    raise ToolError, e.message
  end

  private

  def edits(draft)
    edits = {}
    edits[:subject] = string_argument('subject', max_length: MailDraft::SUBJECT_LENGTH.max) if arguments.key?('subject')
    if arguments.key?('message')
      raise InvalidArguments, 'An estimate\'s text comes from the estimate and can\'t be changed' if draft.estimate?

      edits[:message] = string_argument('message', max_length: MailDraft::MESSAGE_MAX_LENGTH)
    end
    edits
  end
end

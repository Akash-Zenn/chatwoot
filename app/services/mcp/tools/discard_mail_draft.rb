# Drops a waiting email from the Mail page: the customer gets nothing (MailDrafts::DiscardService).
class Mcp::Tools::DiscardMailDraft < Mcp::Tools::BaseTool
  tool name: 'discard_mail_draft',
       title: 'Discard mail draft',
       description: 'Discards an email waiting on Chatwoot\'s Mail page, as the token\'s team member: the customer gets nothing. ' \
                    'This can\'t be undone.',
       input_schema: {
         type: 'object',
         properties: {
           id: { type: 'integer', minimum: 1, description: 'The email\'s id.' },
           code: { type: 'string', description: 'The email\'s code, e.g. "k7m2q".' }
         },
         additionalProperties: false
       }
  writes destructive: true

  def perform
    draft = find_visible_mail_draft
    MailDrafts::DiscardService.new(mail_draft: draft, user: user).perform
    serializer.mail_draft(draft.reload)
  rescue MailDrafts::DeliverService::NotPendingError => e
    raise ToolError, e.message
  end
end

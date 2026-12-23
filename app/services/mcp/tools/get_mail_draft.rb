# One email from the Mail page, by id or by the short code reps use in notes (/send <code>).
class Mcp::Tools::GetMailDraft < Mcp::Tools::BaseTool
  tool name: 'get_mail_draft',
       title: 'Get mail draft',
       description: 'Reads one email from Chatwoot\'s Mail page by its id or its 5-letter code: who it goes to, its subject, ' \
                    'its text, its attachments and whether it was sent.',
       input_schema: {
         type: 'object',
         properties: {
           id: { type: 'integer', minimum: 1, description: 'The email\'s id.' },
           code: { type: 'string', description: 'The email\'s code, e.g. "k7m2q".' }
         },
         additionalProperties: false
       }

  def perform
    serializer.mail_draft_details(find_visible_mail_draft)
  end
end

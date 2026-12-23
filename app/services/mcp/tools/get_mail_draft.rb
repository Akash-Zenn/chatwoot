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
    serializer.mail_draft_details(find_draft)
  end

  private

  def find_draft
    drafts = MailDraft.where(account: account, conversation: visible_conversations)
    id = integer_argument('id', default: nil, min: 1, max: 2**63)
    code = string_argument('code', max_length: MailDraft::CODE_LENGTH)
    raise InvalidArguments, 'Give id or code' if id.nil? && code.nil?

    draft = id ? drafts.find_by(id: id) : drafts.find_by(code: code.downcase)
    raise InvalidArguments, 'No such email that this token\'s team member can see' if draft.nil?

    draft
  end
end

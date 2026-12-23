# The Mail page's emails (MailDraft) in conversations the team member can see, newest first.
class Mcp::Tools::ListMailDrafts < Mcp::Tools::BaseTool
  DEFAULT_LIMIT = 25
  MAX_LIMIT = 100

  tool name: 'list_mail_drafts',
       title: 'List mail drafts',
       description: 'Lists the emails on Chatwoot\'s Mail page, newest first: the follow-ups and estimates the chat assistant wrote ' \
                    'for customers. Pending ones wait for a person on the team to send or discard them. Filter by status or kind.',
       input_schema: {
         type: 'object',
         properties: {
           status: { type: 'string', enum: MailDraft.statuses.keys, description: 'Only emails in this state.' },
           kind: { type: 'string', enum: MailDraft.kinds.keys, description: 'chat = a follow-up, estimate = an estimate with its PDF.' },
           limit: { type: 'integer', minimum: 1, maximum: MAX_LIMIT, description: "Default #{DEFAULT_LIMIT}." }
         },
         additionalProperties: false
       }

  def perform
    drafts = MailDraft.where(account: account, conversation: visible_conversations)
    status = enum_argument('status', MailDraft.statuses.keys)
    kind = enum_argument('kind', MailDraft.kinds.keys)
    drafts = drafts.where(status: status) if status
    drafts = drafts.where(kind: kind) if kind
    drafts = drafts.order(created_at: :desc)
                   .limit(integer_argument('limit', default: DEFAULT_LIMIT, min: 1, max: MAX_LIMIT))
                   .includes(:decided_by, conversation: :contact)
    { mail_drafts: drafts.map { |draft| serializer.mail_draft(draft) } }
  end
end

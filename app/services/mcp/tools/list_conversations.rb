# Lists conversations as the dashboard does (ConversationFinder): filtered by status, assignee,
# inbox, labels or a text search in their messages, newest activity first, 25 to a page.
class Mcp::Tools::ListConversations < Mcp::Tools::BaseTool
  STATUSES = %w[open resolved pending snoozed all].freeze
  ASSIGNEES = %w[all me unassigned assigned].freeze

  tool name: 'list_conversations',
       title: 'List conversations',
       description: 'Lists Chatwoot conversations the team member can see, most recently active first, 25 per page. ' \
                    'Filter by status, assignee, inbox or labels, or find conversations whose messages contain some text. ' \
                    'Use get_conversation to read one.',
       input_schema: {
         type: 'object',
         properties: {
           status: { type: 'string', enum: STATUSES, description: 'Default open. Ignored when query is given.' },
           assignee: { type: 'string', enum: ASSIGNEES, description: 'me = assigned to the token\'s team member. Default all.' },
           inbox_id: { type: 'integer', description: 'Only this inbox.' },
           labels: { type: 'array', items: { type: 'string' }, description: 'Conversations with any of these labels.' },
           query: { type: 'string', description: 'Text to find in the customers\' and team\'s messages.' },
           page: { type: 'integer', minimum: 1, description: 'Default 1.' }
         },
         additionalProperties: false
       }

  def perform
    result = ConversationFinder.new(user, finder_params).perform
    conversations = result[:conversations]
    {
      conversations: conversations.map { |conversation| serializer.conversation(conversation) },
      page: conversations.current_page,
      total_pages: conversations.total_pages,
      counts: result[:count]
    }
  end

  private

  def finder_params
    {
      status: enum_argument('status', STATUSES),
      assignee_type: enum_argument('assignee', ASSIGNEES),
      inbox_id: integer_argument('inbox_id', default: nil, min: 1, max: 2**31),
      labels: string_list_argument('labels').presence,
      q: string_argument('query'),
      page: integer_argument('page', default: 1, min: 1, max: 10_000)
    }.compact.with_indifferent_access
  end
end

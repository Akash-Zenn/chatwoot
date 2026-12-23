# One conversation the team member can see, with its latest messages: the customer's, the team's
# replies, private notes and activity (status changes, assignments, labels).
class Mcp::Tools::GetConversation < Mcp::Tools::BaseTool
  DEFAULT_MESSAGES = 30
  MAX_MESSAGES = 100

  tool name: 'get_conversation',
       title: 'Get conversation',
       description: 'Reads one Chatwoot conversation by its number (the id list_conversations returns): its status, contact, ' \
                    'assignee and labels, and its latest messages oldest first, including private notes and activity.',
       input_schema: {
         type: 'object',
         properties: {
           conversation_id: { type: 'integer', minimum: 1, description: 'The conversation number.' },
           message_limit: {
             type: 'integer', minimum: 1, maximum: MAX_MESSAGES, description: "Latest messages to include. Default #{DEFAULT_MESSAGES}."
           }
         },
         required: ['conversation_id'],
         additionalProperties: false
       }

  def perform
    conversation = find_conversation
    messages = conversation.messages.reorder(created_at: :desc).limit(message_limit).includes(:sender, attachments: { file_attachment: :blob })
    serializer.conversation_details(conversation).merge(
      messages: messages.reverse.map { |message| serializer.message(message) },
      total_messages: conversation.messages.count
    )
  end

  private

  def find_conversation
    id = integer_argument('conversation_id', default: nil, min: 1, max: 2**31, required: true)
    conversation = visible_conversations.find_by(display_id: id)
    raise InvalidArguments, "No conversation #{id} that this token's team member can see" if conversation.nil?

    conversation
  end

  def message_limit
    integer_argument('message_limit', default: DEFAULT_MESSAGES, min: 1, max: MAX_MESSAGES)
  end
end

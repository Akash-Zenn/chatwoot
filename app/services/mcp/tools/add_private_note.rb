# Adds a private note to a conversation, as the token's team member: only the team sees it.
class Mcp::Tools::AddPrivateNote < Mcp::Tools::BaseTool
  MAX_LENGTH = 10_000

  tool name: 'add_private_note',
       title: 'Add private note',
       description: 'Adds a private note to a Chatwoot conversation, as the token\'s team member. Only the team sees it; the ' \
                    'customer does not. Mention a teammate by writing their name.',
       input_schema: {
         type: 'object',
         properties: {
           conversation_id: { type: 'integer', minimum: 1, description: 'The conversation number.' },
           note: { type: 'string', minLength: 1, maxLength: MAX_LENGTH, description: 'The note.' }
         },
         required: %w[conversation_id note],
         additionalProperties: false
       }
  writes

  def perform
    conversation = find_visible_conversation
    content = string_argument('note', required: true, max_length: MAX_LENGTH)
    message = Messages::MessageBuilder.new(user, conversation, { content: content, private: true }.with_indifferent_access).perform
    { added: serializer.message(message), conversation_id: conversation.display_id }
  end
end

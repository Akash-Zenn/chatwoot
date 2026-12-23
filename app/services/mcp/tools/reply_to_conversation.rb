# Sends a reply to the customer, as the token's team member, the way the dashboard's reply box
# does (Messages::MessageBuilder): it goes out through the conversation's channel.
class Mcp::Tools::ReplyToConversation < Mcp::Tools::BaseTool
  MAX_LENGTH = 10_000

  tool name: 'reply_to_conversation',
       title: 'Reply to customer',
       description: 'Sends a reply to the customer in a Chatwoot conversation, as the token\'s team member. The customer sees it. ' \
                    'For a message only the team sees, use add_private_note.',
       input_schema: {
         type: 'object',
         properties: {
           conversation_id: { type: 'integer', minimum: 1, description: 'The conversation number.' },
           message: { type: 'string', minLength: 1, maxLength: MAX_LENGTH, description: 'The reply, as the customer will read it.' }
         },
         required: %w[conversation_id message],
         additionalProperties: false
       }
  writes open_world: true

  def perform
    conversation = find_visible_conversation
    content = string_argument('message', required: true, max_length: MAX_LENGTH)
    message = Messages::MessageBuilder.new(user, conversation, { content: content, private: false }.with_indifferent_access).perform
    { sent: serializer.message(message), conversation_id: conversation.display_id }
  end
end

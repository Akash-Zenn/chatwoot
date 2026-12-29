# Opens, resolves, snoozes or marks a conversation pending, as the dashboard's status menu does:
# opening it as a person takes it over from the AI bot and assigns it to them (an administrator
# only gets it if nobody owns it).
class Mcp::Tools::UpdateConversationStatus < Mcp::Tools::BaseTool
  STATUSES = %w[open resolved pending snoozed].freeze

  tool name: 'update_conversation_status',
       title: 'Change conversation status',
       description: 'Changes a Chatwoot conversation\'s status: open, resolved, pending or snoozed (until snoozed_until, or the ' \
                    'customer\'s next message). Opening it takes the conversation over from the AI bot.',
       input_schema: {
         type: 'object',
         properties: {
           conversation_id: { type: 'integer', minimum: 1, description: 'The conversation number.' },
           status: { type: 'string', enum: STATUSES },
           snoozed_until: { type: 'string', format: 'date-time', description: 'For snoozed: when it opens again (ISO 8601).' }
         },
         required: %w[conversation_id status],
         additionalProperties: false
       }
  writes

  def perform
    conversation = find_visible_conversation
    status = enum_argument('status', STATUSES) || raise(InvalidArguments, 'status is required')
    conversation.status = status
    conversation.snoozed_until = snoozed_until if status == 'snoozed'
    conversation.save!
    take_over(conversation) if conversation.open?
    serializer.conversation(conversation.reload)
  end

  private

  def snoozed_until
    value = arguments['snoozed_until']
    return if value.nil?

    time = value.is_a?(String) ? Time.zone.iso8601(value) : nil
    raise InvalidArguments, 'snoozed_until must be a future ISO 8601 time' if time.nil? || time.past?

    time
  rescue ArgumentError
    raise InvalidArguments, 'snoozed_until must be a future ISO 8601 time'
  end

  def take_over(conversation)
    conversation.with_lock do
      conversation.ai_assignee = nil
      conversation.assignee = user if user.agent? || conversation.assignee_id.blank?
      conversation.save!
    end
  end
end

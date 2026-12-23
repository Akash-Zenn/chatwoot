# What happened in the conversations the team member can see, newest first: customers' messages,
# replies, private notes, activity (status changes, assignments, labels) and Mail page emails.
class Mcp::Tools::GetActivityFeed < Mcp::Tools::BaseTool
  KINDS = %w[customer_message reply private_note activity email].freeze
  DEFAULT_LIMIT = 50
  MAX_LIMIT = 200
  TEXT_LIMIT = 300

  tool name: 'get_activity_feed',
       title: 'Get activity feed',
       description: 'What happened in Chatwoot in a period, newest first: customers\' messages, replies from the team and the bot, ' \
                    'private notes, activity (status changes, assignments, labels) and emails on the Mail page being created, ' \
                    'sent or discarded. Use get_conversation for the full story of one conversation.',
       input_schema: {
         type: 'object',
         properties: Mcp::Period.schema_properties(default: 'last_24_hours').merge(
           kinds: { type: 'array', items: { type: 'string', enum: KINDS }, description: 'Only these kinds of events. Default all.' },
           inbox_id: { type: 'integer', description: 'Only this inbox.' },
           limit: { type: 'integer', minimum: 1, maximum: MAX_LIMIT, description: "Most events to return. Default #{DEFAULT_LIMIT}." }
         ),
         additionalProperties: false
       }

  def perform
    period = Mcp::Period.new(account: account, arguments: arguments, default: 'last_24_hours')
    events = (message_events(period.range) + email_events(period.range)).sort_by { |event| event[:at] }.reverse.first(limit)
    { period: period.to_h, events: events.each { |event| event[:at] = event[:at].iso8601 }, more: events.size == limit }
  end

  private

  def kinds
    @kinds ||= begin
      chosen = string_list_argument('kinds')
      unknown = chosen - KINDS
      raise InvalidArguments, "kinds must be from: #{KINDS.join(', ')}" if unknown.any?

      chosen.presence || KINDS
    end
  end

  def limit
    @limit ||= integer_argument('limit', default: DEFAULT_LIMIT, min: 1, max: MAX_LIMIT)
  end

  def conversations
    @conversations ||= begin
      inbox_id = integer_argument('inbox_id', default: nil, min: 1, max: 2**31)
      inbox_id ? visible_conversations.where(inbox_id: inbox_id) : visible_conversations
    end
  end

  def message_events(range)
    kind_filter = message_kind_filter
    return [] if kind_filter.nil?

    Message.where(account_id: account.id, created_at: range, conversation_id: conversations.select(:id))
           .and(kind_filter)
           .reorder(created_at: :desc)
           .limit(limit)
           .includes(:sender, conversation: :contact)
           .map { |message| message_event(message) }
  end

  def message_kind_filter
    filters = {
      'customer_message' => Message.where(message_type: :incoming, private: false),
      'reply' => Message.where(message_type: [:outgoing, :template], private: false),
      'private_note' => Message.where(private: true),
      'activity' => Message.where(message_type: :activity)
    }
    filters.slice(*kinds).values.reduce { |combined, filter| combined.or(filter) }
  end

  def message_event(message)
    {
      at: message.created_at,
      kind: message_kind(message),
      conversation_id: message.conversation.display_id,
      contact: message.conversation.contact&.name.presence,
      by: serializer.sender_name(message),
      text: message.content.to_s.truncate(TEXT_LIMIT)
    }
  end

  def message_kind(message)
    return 'private_note' if message.private?
    return 'customer_message' if message.incoming?
    return 'activity' if message.activity?

    'reply'
  end

  def email_events(range)
    return [] unless kinds.include?('email')

    drafts = MailDraft.where(account: account, conversation: conversations)
    drafts.where(created_at: range).or(drafts.where(decided_at: range))
          .order(created_at: :desc)
          .limit(limit)
          .includes(:decided_by, conversation: :contact)
          .flat_map { |draft| draft_events(draft, range) }
  end

  def draft_events(draft, range)
    events = []
    events << draft_event(draft, draft.created_at, 'waiting for approval', nil) if range.cover?(draft.created_at)
    if draft.decided_at && range.cover?(draft.decided_at)
      events << draft_event(draft, draft.decided_at, draft.status, draft.decided_by&.available_name)
    end
    events
  end

  def draft_event(draft, time, state, actor)
    {
      at: time,
      kind: 'email',
      conversation_id: draft.conversation.display_id,
      contact: draft.customer_name.presence || draft.conversation.contact&.name.presence,
      by: actor,
      text: "Email #{draft.code} to #{draft.to_email} (#{state}): #{draft.subject}"
    }
  end
end

# Numbers for a period in the conversations the team member can see: new and resolved
# conversations, messages, response and resolution times (from reporting events), labels on new
# conversations and Mail page emails. Also where things stand now: open, waiting, unassigned.
class Mcp::Tools::GetSummary < Mcp::Tools::BaseTool
  TOP_LABELS = 10
  LONGEST_WAITING = 5

  tool name: 'get_summary',
       title: 'Get summary',
       description: 'Summarizes Chatwoot for a period (default today): new, resolved and reopened conversations, handoffs from the ' \
                    'bot, customer messages and replies, average first response, reply and resolution times, labels on new ' \
                    'conversations, and emails on the Mail page. Also where things stand now: open, pending and unassigned ' \
                    'conversations, and the customers waiting longest for a reply.',
       input_schema: {
         type: 'object',
         properties: Mcp::Period.schema_properties(default: 'today').merge(
           inbox_id: { type: 'integer', description: 'Only this inbox.' }
         ),
         additionalProperties: false
       }

  def perform
    period = Mcp::Period.new(account: account, arguments: arguments, default: 'today')
    range = period.range
    {
      period: period.to_h,
      conversations: conversation_counts(range),
      messages: message_counts(range),
      times_in_minutes: average_times(range),
      labels_on_new_conversations: label_counts(range),
      emails: email_counts(range),
      now: current_state
    }
  end

  private

  def conversations
    @conversations ||= begin
      inbox_id = integer_argument('inbox_id', default: nil, min: 1, max: 2**31)
      inbox_id ? visible_conversations.where(inbox_id: inbox_id) : visible_conversations
    end
  end

  def events(name, range)
    ReportingEvent.where(account_id: account.id, name: name, created_at: range, conversation_id: conversations.select(:id))
  end

  def conversation_counts(range)
    {
      new: conversations.where(created_at: range).count,
      resolved: events('conversation_resolved', range).distinct.count(:conversation_id),
      reopened: events('conversation_opened', range).distinct.count(:conversation_id),
      handed_off_by_bot: events('conversation_bot_handoff', range).distinct.count(:conversation_id)
    }
  end

  def message_counts(range)
    messages = Message.where(account_id: account.id, created_at: range, conversation_id: conversations.select(:id))
    {
      from_customers: messages.where(message_type: :incoming, private: false).count,
      replies: messages.where(message_type: [:outgoing, :template], private: false).count,
      private_notes: messages.where(private: true).count
    }
  end

  def average_times(range)
    {
      first_response: average_minutes('first_response', range),
      reply: average_minutes('reply_time', range),
      resolution: average_minutes('conversation_resolved', range)
    }
  end

  def average_minutes(name, range)
    seconds = events(name, range).average(:value)
    seconds && (seconds / 60.0).round(1)
  end

  def label_counts(range)
    tag_name = ActsAsTaggableOn::Tag.arel_table[:name]
    ActsAsTaggableOn::Tagging.joins(:tag)
                             .where(taggable_type: 'Conversation', context: 'labels',
                                    taggable_id: conversations.where(created_at: range).select(:id))
                             .group(tag_name)
                             .order(Arel.star.count.desc)
                             .limit(TOP_LABELS)
                             .count
  end

  def email_counts(range)
    drafts = MailDraft.where(account: account, conversation: conversations)
    {
      created: drafts.where(created_at: range).count,
      sent: drafts.where(status: :sent, decided_at: range).count,
      discarded: drafts.where(status: :discarded, decided_at: range).count,
      failed: drafts.where(status: :failed, decided_at: range).count,
      waiting_for_approval_now: drafts.pending.count
    }
  end

  def current_state
    {
      open: conversations.open.count,
      pending: conversations.pending.count,
      snoozed: conversations.snoozed.count,
      open_unassigned: conversations.open.unassigned.count,
      waiting_for_reply: conversations.open.where.not(waiting_since: nil).count,
      longest_waiting: longest_waiting
    }
  end

  def longest_waiting
    conversations.open.where.not(waiting_since: nil)
                 .order(waiting_since: :asc)
                 .limit(LONGEST_WAITING)
                 .includes(:inbox, :assignee, :team, :contact)
                 .map { |conversation| serializer.conversation(conversation) }
  end
end

# The account's team members: who is online, how many open conversations each has, and how many
# they resolved in a period. Counts cover only conversations the token's team member can see.
class Mcp::Tools::GetTeamStatus < Mcp::Tools::BaseTool
  tool name: 'get_team_status',
       title: 'Get team status',
       description: 'Lists the team in Chatwoot: each member\'s role, whether they are online, busy or offline right now, how many ' \
                    'open conversations are assigned to them, and how many they resolved in a period (default today).',
       input_schema: {
         type: 'object',
         properties: Mcp::Period.schema_properties(default: 'today'),
         additionalProperties: false
       }

  def perform
    period = Mcp::Period.new(account: account, arguments: arguments, default: 'today')
    open_counts = visible_conversations.open.where.not(assignee_id: nil).group(:assignee_id).count
    resolved_counts = resolved_by_member(period.range)
    online = OnlineStatusTracker.get_available_users(account.id)

    members = account.account_users.includes(:user).map do |account_user|
      member(account_user, online, open_counts, resolved_counts)
    end
    { period: period.to_h, members: members.sort_by { |entry| entry[:name].to_s.downcase } }
  end

  private

  def resolved_by_member(range)
    ReportingEvent.where(account_id: account.id, name: 'conversation_resolved', created_at: range,
                         conversation_id: visible_conversations.select(:id))
                  .where.not(user_id: nil)
                  .group(:user_id)
                  .count
  end

  def member(account_user, online, open_counts, resolved_counts)
    user_id = account_user.user_id
    {
      id: user_id,
      name: account_user.user.available_name,
      role: account_user.role,
      availability: online[user_id.to_s] || 'offline',
      open_conversations: open_counts.fetch(user_id, 0),
      resolved_in_period: resolved_counts.fetch(user_id, 0)
    }
  end
end

# Assigns a conversation to a team member and/or a team, as the dashboard does
# (Conversations::AssignmentService for the member). null clears the assignee or the team.
class Mcp::Tools::AssignConversation < Mcp::Tools::BaseTool
  tool name: 'assign_conversation',
       title: 'Assign conversation',
       description: 'Assigns a Chatwoot conversation to a team member (assignee_id, from get_team_status) and/or a team (team_id). ' \
                    'Pass null to unassign. Assigning a member takes the conversation over from the AI bot.',
       input_schema: {
         type: 'object',
         properties: {
           conversation_id: { type: 'integer', minimum: 1, description: 'The conversation number.' },
           assignee_id: { type: %w[integer null], description: 'The team member\'s id, or null to unassign.' },
           team_id: { type: %w[integer null], description: 'The team\'s id, or null for no team.' }
         },
         required: ['conversation_id'],
         additionalProperties: false
       }
  writes

  def perform
    conversation = find_visible_conversation
    raise InvalidArguments, 'Give assignee_id, team_id or both' unless arguments.key?('assignee_id') || arguments.key?('team_id')

    # The team first: changing it drops an assignee who isn't in the new team.
    assign_team(conversation) if arguments.key?('team_id')
    assign_member(conversation) if arguments.key?('assignee_id')
    serializer.conversation(conversation.reload)
  end

  private

  def assign_team(conversation)
    team = team_argument
    conversation.with_lock { conversation.update!(team: team) }
  end

  def assign_member(conversation)
    Conversations::AssignmentService.new(conversation: conversation, assignee_id: member_argument&.id).perform
  end

  def member_argument
    id = arguments['assignee_id']
    return if id.nil?

    member = account.users.find_by(id: integer_argument('assignee_id', default: nil, min: 1, max: 2**31))
    raise InvalidArguments, "No team member #{id} in this account" if member.nil?

    member
  end

  def team_argument
    id = arguments['team_id']
    return if id.nil?

    team = account.teams.find_by(id: integer_argument('team_id', default: nil, min: 1, max: 2**63))
    raise InvalidArguments, "No team #{id} in this account" if team.nil?

    team
  end
end

# One contact, with the conversations of theirs the team member can see.
class Mcp::Tools::GetContact < Mcp::Tools::BaseTool
  CONVERSATIONS_LIMIT = 20

  tool name: 'get_contact',
       title: 'Get contact',
       description: "Reads one Chatwoot contact by id (from search_contacts or a conversation): their details and up to #{CONVERSATIONS_LIMIT} " \
                    'of their conversations, most recently active first.',
       input_schema: {
         type: 'object',
         properties: {
           contact_id: { type: 'integer', minimum: 1, description: 'The contact id.' }
         },
         required: ['contact_id'],
         additionalProperties: false
       }

  def perform
    id = integer_argument('contact_id', default: nil, min: 1, max: 2**31, required: true)
    contact = account.contacts.find_by(id: id)
    raise InvalidArguments, "No contact #{id}" if contact.nil?

    serializer.contact(contact).merge(conversations: conversations_of(contact))
  end

  private

  def conversations_of(contact)
    visible_conversations.where(contact: contact)
                         .order(last_activity_at: :desc)
                         .limit(CONVERSATIONS_LIMIT)
                         .includes(:inbox, :assignee, :team, :contact)
                         .map { |conversation| serializer.conversation(conversation) }
  end
end

# Finds contacts by name, email, phone number or identifier, as the dashboard's contact search does.
class Mcp::Tools::SearchContacts < Mcp::Tools::BaseTool
  LIMIT = 25

  tool name: 'search_contacts',
       title: 'Search contacts',
       description: 'Finds Chatwoot contacts whose name, email, phone number or identifier contains the text. ' \
                    "Returns up to #{LIMIT}, most recently active first. Use get_contact for one contact's details and conversations.",
       input_schema: {
         type: 'object',
         properties: {
           query: { type: 'string', minLength: 2, description: 'Part of a name, email, phone number or identifier.' }
         },
         required: ['query'],
         additionalProperties: false
       }

  def perform
    term = string_argument('query', required: true, max_length: 100)
    raise InvalidArguments, 'query must be at least 2 characters' if term.length < 2

    contacts = account.contacts.where(matching(term)).order(last_activity_at: :desc).limit(LIMIT)
    { contacts: contacts.map { |contact| serializer.contact(contact) } }
  end

  private

  def matching(term)
    pattern = "%#{Contact.sanitize_sql_like(term)}%"
    table = Contact.arel_table
    table[:name].matches(pattern)
                .or(table[:email].matches(pattern))
                .or(table[:phone_number].matches(pattern))
                .or(table[:identifier].matches(pattern))
  end
end

# Adds and removes a conversation's labels. Only the account's labels (Settings → Labels) can be added.
class Mcp::Tools::UpdateLabels < Mcp::Tools::BaseTool
  tool name: 'update_labels',
       title: 'Update labels',
       description: 'Adds labels to and removes labels from a Chatwoot conversation. Only labels that exist in the account can ' \
                    'be added; the error lists them.',
       input_schema: {
         type: 'object',
         properties: {
           conversation_id: { type: 'integer', minimum: 1, description: 'The conversation number.' },
           add: { type: 'array', items: { type: 'string' }, description: 'Labels to add.' },
           remove: { type: 'array', items: { type: 'string' }, description: 'Labels to remove.' }
         },
         required: ['conversation_id'],
         additionalProperties: false
       }
  writes

  def perform
    conversation = find_visible_conversation
    to_add = string_list_argument('add')
    to_remove = string_list_argument('remove')
    raise InvalidArguments, 'Give labels to add or remove' if to_add.empty? && to_remove.empty?

    check_known(to_add)
    conversation.update_labels((conversation.label_list + to_add - to_remove).uniq)
    { conversation_id: conversation.display_id, labels: conversation.reload.label_list }
  end

  private

  def check_known(labels)
    known = account.labels.pluck(:title)
    unknown = labels - known
    raise InvalidArguments, "Unknown labels: #{unknown.join(', ')}. The account's labels: #{known.join(', ')}" if unknown.any?
  end
end

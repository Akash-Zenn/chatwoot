# One MCP tool. A subclass declares its name, title, description and JSON Schema input, and
# implements #perform, which returns a Hash: the tool's structured result.
#
# A tool runs as the token's team member (Current.user, Current.account, Current.account_user are
# set by McpController), so it must only return what that person can see in Chatwoot, and a tool
# that changes something does it as they would in the dashboard, through the same services.
#
# The annotations tell assistants what a tool does: a tool that `writes` changes data; a destructive
# one drops something; an open_world one reaches people outside the team (customers).
class Mcp::Tools::BaseTool
  # The tool can't do what was asked. The message goes back to the assistant.
  class ToolError < StandardError; end
  # The caller's arguments don't fit the tool's input.
  class InvalidArguments < ToolError; end

  class << self
    attr_reader :tool_name, :title, :description, :input_schema

    def tool(name:, title:, description:, input_schema:)
      @tool_name = name
      @title = title
      @description = description
      @input_schema = input_schema
    end

    # Declares that the tool changes data.
    def writes(destructive: false, open_world: false)
      @writes = true
      @destructive = destructive
      @open_world = open_world
    end

    def read_only?
      !@writes
    end

    def open_world?
      @open_world || false
    end

    # The entry in tools/list.
    def definition
      {
        name: tool_name,
        title: title,
        description: description,
        inputSchema: input_schema,
        annotations: annotations
      }
    end

    private

    def annotations
      hints = { title: title, readOnlyHint: read_only?, openWorldHint: open_world? }
      read_only? ? hints : hints.merge(destructiveHint: @destructive)
    end
  end

  def initialize(arguments)
    @arguments = arguments
  end

  private

  attr_reader :arguments

  def user
    Current.user
  end

  def account
    Current.account
  end

  def serializer
    @serializer ||= Mcp::Serializer.new
  end

  def string_argument(name, required: false, max_length: 200)
    value = arguments[name]
    raise InvalidArguments, "#{name} is required" if required && value.blank?
    return if value.nil?
    raise InvalidArguments, "#{name} must be a string" unless value.is_a?(String)
    raise InvalidArguments, "#{name} must be at most #{max_length} characters" if value.length > max_length

    value.strip.presence
  end

  def integer_argument(name, default:, min:, max:, required: false)
    value = arguments[name]
    raise InvalidArguments, "#{name} is required" if required && value.nil?
    return default if value.nil?
    raise InvalidArguments, "#{name} must be an integer from #{min} to #{max}" unless value.is_a?(Integer) && value.between?(min, max)

    value
  end

  def enum_argument(name, values, default: nil)
    value = arguments[name]
    return default if value.nil?
    raise InvalidArguments, "#{name} must be one of: #{values.join(', ')}" unless values.include?(value)

    value
  end

  def string_list_argument(name, max_items: 20)
    value = arguments[name]
    return [] if value.nil?
    unless value.is_a?(Array) && value.size <= max_items && value.all?(String)
      raise InvalidArguments, "#{name} must be a list of up to #{max_items} strings"
    end

    value.map(&:strip).compact_blank
  end

  # The conversations the team member can see, as in the dashboard.
  def visible_conversations
    Conversations::PermissionFilterService.new(account.conversations, user, account).perform
  end

  # The conversation named by its number in the conversation_id argument.
  def find_visible_conversation
    id = integer_argument('conversation_id', default: nil, min: 1, max: 2**31, required: true)
    conversation = visible_conversations.find_by(display_id: id)
    raise InvalidArguments, "No conversation #{id} that this token's team member can see" if conversation.nil?

    conversation
  end

  # The Mail page email named by the id or code argument.
  def find_visible_mail_draft
    drafts = MailDraft.where(account: account, conversation: visible_conversations)
    id = integer_argument('id', default: nil, min: 1, max: 2**63)
    code = string_argument('code', max_length: MailDraft::CODE_LENGTH)
    raise InvalidArguments, 'Give id or code' if id.nil? && code.nil?

    draft = id ? drafts.find_by(id: id) : drafts.find_by(code: code.downcase)
    raise InvalidArguments, 'No such email that this token\'s team member can see' if draft.nil?

    draft
  end
end

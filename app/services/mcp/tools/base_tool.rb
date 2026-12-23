# One MCP tool. A subclass declares its name, title, description and JSON Schema input, and
# implements #perform, which returns a Hash: the tool's structured result.
#
# A tool runs as the token's team member (Current.user, Current.account, Current.account_user are
# set by McpController), so it must only return what that person can see in Chatwoot.
class Mcp::Tools::BaseTool
  # The caller's arguments don't fit the tool's input. The message goes back to the assistant.
  class InvalidArguments < StandardError; end

  class << self
    attr_reader :tool_name, :title, :description, :input_schema

    def tool(name:, title:, description:, input_schema:, read_only: true)
      @tool_name = name
      @title = title
      @description = description
      @input_schema = input_schema
      @read_only = read_only
    end

    def read_only?
      @read_only
    end

    # The entry in tools/list.
    def definition
      {
        name: tool_name,
        title: title,
        description: description,
        inputSchema: input_schema,
        annotations: { title: title, readOnlyHint: read_only?, openWorldHint: false }
      }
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
end

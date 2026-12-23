# Answers one MCP JSON-RPC message for an MCP token (stateless Streamable HTTP: every request
# stands alone, so there is no MCP session to keep). It lists and runs only the tools the token
# allows. Returns the JSON-RPC response Hash, or nil for a notification, which gets no response.
#
# Errors in the protocol (an unknown method, a malformed request) are JSON-RPC errors; a tool that
# can't do what was asked answers with isError, so the assistant sees why and can try again.
class Mcp::Server
  SUPPORTED_PROTOCOL_VERSIONS = %w[2025-11-25 2025-06-18 2025-03-26].freeze
  SERVER_NAME = 'chatwoot'.freeze

  PARSE_ERROR = -32_700
  INVALID_REQUEST = -32_600
  METHOD_NOT_FOUND = -32_601
  INVALID_PARAMS = -32_602

  INSTRUCTIONS = <<~TEXT.squish.freeze
    Chatwoot is the team's customer conversation inbox. These tools read it as one team member and
    see only the conversations that person can see. Conversations are named by their number;
    each result has a url to open it in Chatwoot.
  TEXT

  def initialize(mcp_token)
    @mcp_token = mcp_token
  end

  def handle(message)
    return error_response(nil, INVALID_REQUEST, 'Expected a JSON-RPC request object') unless message.is_a?(Hash) && message['jsonrpc'] == '2.0'
    return if message['id'].nil? && message['method'].is_a?(String) # a notification, such as notifications/initialized

    params = message['params'].is_a?(Hash) ? message['params'] : {}
    dispatch(message['id'], message['method'], params)
  end

  def self.parse_error
    { jsonrpc: '2.0', id: nil, error: { code: PARSE_ERROR, message: 'The request body is not valid JSON' } }
  end

  private

  def dispatch(id, method, params)
    case method
    when 'initialize' then result(id, initialize_result(params))
    when 'ping' then result(id, {})
    when 'tools/list' then result(id, { tools: allowed_tools.map(&:definition) })
    when 'tools/call' then call_tool(id, params)
    else error_response(id, METHOD_NOT_FOUND, "Unknown method: #{method}")
    end
  end

  def initialize_result(params)
    requested = params['protocolVersion']
    {
      protocolVersion: SUPPORTED_PROTOCOL_VERSIONS.include?(requested) ? requested : SUPPORTED_PROTOCOL_VERSIONS.first,
      capabilities: { tools: { listChanged: false } },
      serverInfo: { name: SERVER_NAME, title: 'Chatwoot', version: Chatwoot.config[:version].to_s },
      instructions: INSTRUCTIONS
    }
  end

  def allowed_tools
    Mcp::Tools::REGISTRY.select { |tool| @mcp_token.allows?(tool.tool_name) }
  end

  def call_tool(id, params)
    tool = Mcp::Tools.find(params['name'])
    return error_response(id, INVALID_PARAMS, "Unknown tool: #{params['name']}") if tool.nil? || !@mcp_token.allows?(tool.tool_name)

    arguments = params['arguments'] || {}
    return error_response(id, INVALID_PARAMS, 'arguments must be an object') unless arguments.is_a?(Hash)

    result(id, tool_result(tool.new(arguments).perform))
  rescue Mcp::Tools::BaseTool::ToolError => e
    result(id, tool_error(e.message))
  rescue ActiveRecord::RecordInvalid => e
    result(id, tool_error(e.record.errors.full_messages.to_sentence))
  end

  def tool_result(payload)
    { content: [{ type: 'text', text: payload.to_json }], structuredContent: payload, isError: false }
  end

  def tool_error(message)
    { content: [{ type: 'text', text: message }], isError: true }
  end

  def result(id, payload)
    { jsonrpc: '2.0', id: id, result: payload }
  end

  def error_response(id, code, message)
    { jsonrpc: '2.0', id: id, error: { code: code, message: message } }
  end
end

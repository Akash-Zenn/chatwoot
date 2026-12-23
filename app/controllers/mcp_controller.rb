# The account's MCP server, for AI assistants such as Claude, ChatGPT and Grok:
#
#   POST /mcp   one JSON-RPC message (MCP Streamable HTTP, stateless), answered as JSON
#
# The caller sends an MCP token an administrator created (Authorization: Bearer cwmcp_…). The token
# names the account and the team member the tools act as, and which tools it may call (McpToken).
# GET and DELETE answer 405: there is no server-initiated stream and no MCP session to end.
class McpController < ActionController::API
  include RequestExceptionHandler

  MAX_BODY_BYTES = 1.megabyte

  around_action :handle_with_exception
  before_action :reject_cross_origin_browsers
  before_action :authenticate_mcp_token, only: :create

  def create
    return head :content_too_large if request.content_length.to_i > MAX_BODY_BYTES

    message = parse_message
    return render(json: Mcp::Server.parse_error, status: :bad_request) if message.nil?

    response_body = Mcp::Server.new(@mcp_token).handle(message)
    response_body.nil? ? head(:accepted) : render(json: response_body)
  end

  def not_allowed
    response.set_header('Allow', 'POST')
    head :method_not_allowed
  end

  private

  def parse_message
    JSON.parse(request.raw_post)
  rescue JSON::ParserError
    nil
  end

  def authenticate_mcp_token
    scheme, token = request.authorization.to_s.split(' ', 2)
    @mcp_token = McpToken.authenticate(token) if scheme&.casecmp?('Bearer')
    return render_invalid_token if @mcp_token.nil?

    @mcp_token.record_use!
    Current.account = @mcp_token.account
    Current.user = @mcp_token.user
    Current.account_user = @mcp_token.account_user
  end

  def render_invalid_token
    response.set_header('WWW-Authenticate', 'Bearer error="invalid_token"')
    render json: { error: 'Missing, expired or revoked MCP token' }, status: :unauthorized
  end

  # A web page in a browser must not reach the server with a visitor's credentials (DNS rebinding):
  # browsers send Origin, assistants' servers and desktop apps don't.
  def reject_cross_origin_browsers
    origin = request.headers['Origin']
    return if origin.blank? || origin == request.base_url

    render json: { error: 'Cross-origin requests are not allowed' }, status: :forbidden
  end
end

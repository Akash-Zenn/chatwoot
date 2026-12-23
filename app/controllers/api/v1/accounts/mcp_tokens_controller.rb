# MCP tokens for the account's MCP server (McpController), managed by administrators:
#
#   GET    mcp_tokens         every token, newest first, with its status (active, expired, revoked)
#   GET    mcp_tokens/tools   the tools a token can be given
#   POST   mcp_tokens         create one: name, user_id (the member it acts as), tools, expires_at
#                             (ISO 8601; null for never). The answer has the token, shown only now.
#   PATCH  mcp_tokens/:id     change a token's name, tools or expires_at (null for never); the
#                             member it acts as and its secret stay the same
#   DELETE mcp_tokens/:id     revoke one; it stays listed as revoked
class Api::V1::Accounts::McpTokensController < Api::V1::Accounts::BaseController
  before_action :check_authorization
  before_action :fetch_mcp_token, only: [:update, :destroy]

  def index
    @mcp_tokens = McpToken.where(account: Current.account).latest.includes(:user, :created_by)
  end

  def tools
    render json: { payload: Mcp::Tools.catalog }
  end

  def create
    @mcp_token = McpToken.create!(token_params.merge(account: Current.account, created_by: Current.user))
  end

  def update
    @mcp_token.update!(params.permit(:name, :expires_at, tools: []))
    render :show
  end

  def destroy
    @mcp_token.revoke!
    render :show
  end

  private

  def fetch_mcp_token
    @mcp_token = McpToken.where(account: Current.account).find(params[:id])
  end

  def token_params
    params.permit(:name, :user_id, :expires_at, tools: [])
  end
end

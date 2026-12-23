json.partial! 'mcp_token', mcp_token: @mcp_token
# The token itself: this is the only time it is shown.
json.token @mcp_token.plain_token

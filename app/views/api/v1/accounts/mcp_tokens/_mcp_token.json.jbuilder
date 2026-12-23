json.id mcp_token.id
json.name mcp_token.name
json.token_hint mcp_token.token_hint
json.status mcp_token.status
json.tools mcp_token.tools
json.user do
  json.id mcp_token.user.id
  json.name mcp_token.user.available_name
end
json.created_by_name mcp_token.created_by&.available_name
json.expires_at mcp_token.expires_at&.to_i
json.revoked_at mcp_token.revoked_at&.to_i
json.last_used_at mcp_token.last_used_at&.to_i
json.created_at mcp_token.created_at.to_i

json.payload @mcp_tokens do |mcp_token|
  json.partial! 'mcp_token', mcp_token: mcp_token
end

/* global axios */
import ApiClient from './ApiClient';

// Tokens for the account's MCP server, which AI assistants use to read Chatwoot.
class McpTokensAPI extends ApiClient {
  constructor() {
    super('mcp_tokens', { accountScoped: true });
  }

  getTools() {
    return axios.get(`${this.url}/tools`);
  }
}

export default new McpTokensAPI();

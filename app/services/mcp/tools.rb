# The tools the account's MCP server (McpController) offers. An administrator picks which of them
# each MCP token may call (McpToken#tools); the server lists and runs only those.
module Mcp::Tools
  REGISTRY = [
    Mcp::Tools::ListConversations,
    Mcp::Tools::GetConversation,
    Mcp::Tools::SearchContacts,
    Mcp::Tools::GetContact,
    Mcp::Tools::ListMailDrafts,
    Mcp::Tools::GetMailDraft,
    Mcp::Tools::GetActivityFeed,
    Mcp::Tools::GetSummary,
    Mcp::Tools::GetTeamStatus,
    Mcp::Tools::ReplyToConversation,
    Mcp::Tools::AddPrivateNote,
    Mcp::Tools::AssignConversation,
    Mcp::Tools::UpdateConversationStatus,
    Mcp::Tools::UpdateLabels,
    Mcp::Tools::SendMailDraft,
    Mcp::Tools::DiscardMailDraft
  ].freeze

  def self.names
    REGISTRY.map(&:tool_name)
  end

  def self.find(name)
    REGISTRY.find { |tool| tool.tool_name == name }
  end

  # What an administrator chooses from when creating a token.
  def self.catalog
    REGISTRY.map do |tool|
      {
        name: tool.tool_name, title: tool.title, description: tool.description,
        read_only: tool.read_only?, reaches_customers: tool.open_world?
      }
    end
  end
end

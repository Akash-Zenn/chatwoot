# Tokens an administrator creates so an AI assistant (Claude, ChatGPT, Grok…) can use the account's
# MCP server (POST /mcp) as one team member, with only the tools the administrator picked.
# Only a SHA-256 digest of the token is stored; the token itself is shown once, when it is created.
class CreateMcpTokens < ActiveRecord::Migration[8.0]
  def change
    create_table :mcp_tokens do |t|
      t.references :account, null: false, index: true
      # The team member the token acts as: it sees what they see, and actions are theirs.
      t.references :user, null: false, index: true
      t.references :created_by, index: false
      t.string :name, null: false
      t.string :token_digest, null: false
      # The first characters of the token, so people can tell their tokens apart.
      t.string :token_hint, null: false
      t.string :tools, array: true, null: false, default: []
      # Null: never expires.
      t.datetime :expires_at
      t.datetime :revoked_at
      t.datetime :last_used_at
      t.timestamps
    end
    add_index :mcp_tokens, :token_digest, unique: true
  end
end

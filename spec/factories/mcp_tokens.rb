FactoryBot.define do
  factory :mcp_token do
    account
    user { association :user, account: account }
    name { 'Claude for the sales team' }
    tools { %w[list_conversations get_conversation] }
  end
end

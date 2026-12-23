require 'rails_helper'

RSpec.describe 'McpTokensController', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:base_url) { "/api/v1/accounts/#{account.id}/mcp_tokens" }

  describe 'GET /api/v1/accounts/{account.id}/mcp_tokens' do
    let!(:mcp_token) { create(:mcp_token, account: account, user: agent, created_by: admin) }

    it 'lists the account\'s tokens for an administrator, without the secret' do
      get base_url, headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:success)
      payload = response.parsed_body['payload']
      expect(payload.pluck('id')).to eq([mcp_token.id])
      expect(payload.first).to include('status' => 'active', 'token_hint' => mcp_token.token_hint, 'created_by_name' => admin.available_name)
      expect(payload.first['user']).to include('id' => agent.id)
      expect(payload.first).not_to have_key('token')
    end

    it 'is not for agents' do
      get base_url, headers: agent.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unauthorized)
    end
  end

  describe 'GET /api/v1/accounts/{account.id}/mcp_tokens/tools' do
    it 'lists the tools a token can be given' do
      get "#{base_url}/tools", headers: admin.create_new_auth_token, as: :json

      expect(response.parsed_body['payload'].pluck('name')).to eq(Mcp::Tools.names)
    end
  end

  describe 'POST /api/v1/accounts/{account.id}/mcp_tokens' do
    it 'creates a token for a team member and shows its secret once' do
      expires_at = 30.days.from_now.change(usec: 0)

      post base_url, params: { name: 'Grok', user_id: agent.id, tools: %w[list_conversations], expires_at: expires_at.iso8601 },
                     headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:success)
      body = response.parsed_body
      mcp_token = McpToken.find(body['id'])
      expect(McpToken.authenticate(body['token'])).to eq(mcp_token)
      expect(mcp_token).to have_attributes(user: agent, created_by: admin, tools: %w[list_conversations], expires_at: expires_at)
    end

    it 'creates a token that never expires' do
      post base_url, params: { name: 'Claude', user_id: agent.id, tools: %w[list_conversations] }, headers: admin.create_new_auth_token, as: :json

      expect(McpToken.find(response.parsed_body['id']).expires_at).to be_nil
    end

    it 'refuses a member of another account' do
      outsider = create(:user, account: create(:account))

      post base_url, params: { name: 'Claude', user_id: outsider.id, tools: %w[list_conversations] }, headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unprocessable_content)
    end

    it 'refuses unknown tools' do
      post base_url, params: { name: 'Claude', user_id: agent.id, tools: %w[delete_everything] }, headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unprocessable_content)
    end

    it 'is not for agents' do
      post base_url, params: { name: 'Mine', user_id: agent.id, tools: %w[list_conversations] }, headers: agent.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unauthorized)
      expect(McpToken.count).to eq(0)
    end
  end

  describe 'PATCH /api/v1/accounts/{account.id}/mcp_tokens/:id' do
    let!(:mcp_token) { create(:mcp_token, account: account, user: agent, tools: %w[list_conversations], expires_at: 7.days.from_now) }
    let(:other_agent) { create(:user, account: account, role: :agent) }

    it 'changes the name, tools and expiry but keeps the member and the secret' do
      secret = mcp_token.plain_token

      patch "#{base_url}/#{mcp_token.id}",
            params: { name: 'Claude for sales', tools: %w[list_conversations add_private_note], expires_at: nil, user_id: other_agent.id },
            headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:success)
      expect(response.parsed_body).not_to have_key('token')
      expect(mcp_token.reload).to have_attributes(name: 'Claude for sales', tools: %w[list_conversations add_private_note],
                                                  expires_at: nil, user: agent)
      expect(McpToken.authenticate(secret)).to eq(mcp_token)
    end

    it 'leaves the expiry alone when it is not sent' do
      expires_at = mcp_token.expires_at

      patch "#{base_url}/#{mcp_token.id}", params: { name: 'Renamed' }, headers: admin.create_new_auth_token, as: :json

      expect(mcp_token.reload.expires_at).to eq(expires_at)
    end

    it 'brings an expired token back with a new expiry' do
      travel 8.days do
        expect(McpToken.authenticate(mcp_token.plain_token)).to be_nil

        patch "#{base_url}/#{mcp_token.id}", params: { expires_at: 30.days.from_now.iso8601 }, headers: admin.create_new_auth_token, as: :json

        expect(response.parsed_body['status']).to eq('active')
        expect(McpToken.authenticate(mcp_token.plain_token)).to eq(mcp_token)
      end
    end

    it 'refuses a past expiry and an empty tool list' do
      patch "#{base_url}/#{mcp_token.id}", params: { expires_at: 1.day.ago.iso8601 }, headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:unprocessable_content)

      patch "#{base_url}/#{mcp_token.id}", params: { tools: [] }, headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:unprocessable_content)
      expect(mcp_token.reload.tools).to eq(%w[list_conversations])
    end

    it 'refuses to change a revoked token' do
      mcp_token.revoke!

      patch "#{base_url}/#{mcp_token.id}", params: { name: 'Back again' }, headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect(mcp_token.reload.name).not_to eq('Back again')
    end

    it 'is not for agents' do
      patch "#{base_url}/#{mcp_token.id}", params: { name: 'Mine' }, headers: agent.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unauthorized)
    end

    it 'does not reach another account\'s token' do
      foreign_token = create(:mcp_token)

      patch "#{base_url}/#{foreign_token.id}", params: { name: 'Mine' }, headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:not_found)
    end
  end

  describe 'DELETE /api/v1/accounts/{account.id}/mcp_tokens/:id' do
    let!(:mcp_token) { create(:mcp_token, account: account, user: agent) }

    it 'revokes the token' do
      delete "#{base_url}/#{mcp_token.id}", headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:success)
      expect(response.parsed_body['status']).to eq('revoked')
      expect(McpToken.authenticate(mcp_token.plain_token)).to be_nil
    end

    it 'does not reach another account\'s token' do
      foreign_token = create(:mcp_token)

      delete "#{base_url}/#{foreign_token.id}", headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:not_found)
      expect(foreign_token.reload.revoked_at).to be_nil
    end
  end
end

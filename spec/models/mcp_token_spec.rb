require 'rails_helper'

RSpec.describe McpToken do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }

  describe 'creation' do
    it 'shows the token once and stores only its digest' do
      mcp_token = create(:mcp_token, account: account, user: agent)

      expect(mcp_token.plain_token).to start_with(described_class::PREFIX)
      expect(mcp_token.token_digest).to eq(described_class.digest(mcp_token.plain_token))
      expect(mcp_token.token_hint).to eq(mcp_token.plain_token.first(10))
      expect(described_class.find(mcp_token.id).plain_token).to be_nil
    end

    it 'needs at least one known tool' do
      expect(build(:mcp_token, account: account, user: agent, tools: [])).not_to be_valid

      mcp_token = build(:mcp_token, account: account, user: agent, tools: %w[list_conversations drop_tables])

      expect(mcp_token).not_to be_valid
      expect(mcp_token.errors[:tools]).to include('has unknown tools: drop_tables')
    end

    it 'acts only as a member of its account' do
      outsider = create(:user, account: create(:account))

      mcp_token = build(:mcp_token, account: account, user: outsider)

      expect(mcp_token).not_to be_valid
      expect(mcp_token.errors[:user]).to include('must be a member of the account')
    end

    it 'can never expire, but cannot start expired' do
      expect(build(:mcp_token, account: account, user: agent, expires_at: nil)).to be_valid
      expect(build(:mcp_token, account: account, user: agent, expires_at: 1.minute.ago)).not_to be_valid
    end
  end

  describe '.authenticate' do
    let!(:mcp_token) { create(:mcp_token, account: account, user: agent, expires_at: 1.day.from_now) }
    let(:secret) { mcp_token.plain_token }

    it 'finds an active token by its secret' do
      expect(described_class.authenticate(secret)).to eq(mcp_token)
      expect(described_class.authenticate("#{secret}x")).to be_nil
      expect(described_class.authenticate(nil)).to be_nil
    end

    it 'refuses an expired token' do
      travel_to(2.days.from_now) do
        expect(described_class.authenticate(secret)).to be_nil
        expect(mcp_token.status).to eq('expired')
      end
    end

    it 'refuses a revoked token' do
      mcp_token.revoke!

      expect(described_class.authenticate(secret)).to be_nil
      expect(mcp_token.status).to eq('revoked')
    end

    it 'refuses a token whose member left the account' do
      AccountUser.find_by(account: account, user: agent).destroy!

      expect(described_class.authenticate(secret)).to be_nil
    end

    it 'refuses a token of a suspended account' do
      account.update!(status: :suspended)

      expect(described_class.authenticate(secret)).to be_nil
    end
  end
end

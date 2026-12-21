require 'rails_helper'

RSpec.describe 'MailDraftsController', type: :request do
  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account) }
  let(:other_inbox) { create(:inbox, account: account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, assignee: agent) }
  let(:hidden_conversation) { create(:conversation, account: account, inbox: other_inbox) }
  let!(:visible_draft) { create(:mail_draft, conversation: conversation) }
  let!(:hidden_draft) { create(:mail_draft, conversation: hidden_conversation) }
  let(:resend_env) { { RESEND_API_KEY: 're_test', MAIL_DRAFTS_FROM: 'ZenSpace Events <events@zenspace.test>' } }

  before { create(:inbox_member, user: agent, inbox: inbox) }

  describe 'GET /api/v1/accounts/{account.id}/mail_drafts' do
    it 'returns unauthorized without a login' do
      get "/api/v1/accounts/#{account.id}/mail_drafts"

      expect(response).to have_http_status(:unauthorized)
    end

    it 'lists only drafts in conversations the user can see, marking theirs' do
      get "/api/v1/accounts/#{account.id}/mail_drafts", headers: agent.create_new_auth_token, as: :json

      expect(response).to have_http_status(:success)
      payload = response.parsed_body['payload']
      expect(payload.pluck('id')).to eq([visible_draft.id])
      expect(payload.first).to include('mine' => true, 'status' => 'pending', 'code' => visible_draft.code)
      expect(payload.first['conversation']).to include('id' => conversation.display_id, 'inbox_name' => inbox.name)
    end
  end

  describe 'PATCH /api/v1/accounts/{account.id}/mail_drafts/:id' do
    it 'saves edits to a waiting draft' do
      patch "/api/v1/accounts/#{account.id}/mail_drafts/#{visible_draft.id}",
            params: { subject: 'New subject', message: 'New text' }, headers: agent.create_new_auth_token, as: :json

      expect(response).to have_http_status(:success)
      expect(visible_draft.reload).to have_attributes(subject: 'New subject', message: 'New text', status: 'pending')
    end

    it 'refuses a draft in a conversation the user cannot see' do
      patch "/api/v1/accounts/#{account.id}/mail_drafts/#{hidden_draft.id}",
            params: { subject: 'New subject' }, headers: agent.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unauthorized)
      expect(hidden_draft.reload.subject).not_to eq('New subject')
    end
  end

  describe 'POST /api/v1/accounts/{account.id}/mail_drafts/:id/deliver' do
    it 'sends the edited draft through Resend as the current user' do
      resend = stub_request(:post, MailDrafts::ResendClient::ENDPOINT)
               .with { |request| JSON.parse(request.body).values_at('to', 'subject') == [['jane@acme.test'], 'New subject'] }
               .to_return(status: 200, body: { id: 'resend-1' }.to_json, headers: { 'Content-Type' => 'application/json' })

      with_modified_env(**resend_env) do
        post "/api/v1/accounts/#{account.id}/mail_drafts/#{visible_draft.id}/deliver",
             params: { subject: 'New subject' }, headers: agent.create_new_auth_token, as: :json
      end

      expect(response).to have_http_status(:success)
      expect(resend).to have_been_requested
      expect(visible_draft.reload).to have_attributes(status: 'sent', decided_by: agent, provider_message_id: 'resend-1')
      expect(conversation.messages.where(private: true).last.content).to include("sent `#{visible_draft.code}`")
    end

    it 'refuses a draft that is no longer waiting' do
      visible_draft.update!(status: :sent)

      post "/api/v1/accounts/#{account.id}/mail_drafts/#{visible_draft.id}/deliver", headers: agent.create_new_auth_token, as: :json

      expect(response).to have_http_status(:conflict)
    end

    it 'keeps the draft waiting with the error when sending fails' do
      stub_request(:post, MailDrafts::ResendClient::ENDPOINT).to_return(status: 500, body: { message: 'down' }.to_json)

      with_modified_env(**resend_env) do
        post "/api/v1/accounts/#{account.id}/mail_drafts/#{visible_draft.id}/deliver", headers: agent.create_new_auth_token, as: :json
      end

      expect(response).to have_http_status(:bad_gateway)
      expect(visible_draft.reload).to have_attributes(status: 'pending', error: include('500'))
    end
  end

  describe 'POST /api/v1/accounts/{account.id}/mail_drafts/:id/discard' do
    it 'drops the draft' do
      post "/api/v1/accounts/#{account.id}/mail_drafts/#{visible_draft.id}/discard", headers: agent.create_new_auth_token, as: :json

      expect(response).to have_http_status(:success)
      expect(visible_draft.reload).to have_attributes(status: 'discarded', decided_by: agent)
    end
  end
end

require 'rails_helper'

RSpec.describe 'Conversations MailDraftsController', type: :request do
  let(:account) { create(:account) }
  let(:conversation) { create(:conversation, account: account, status: :resolved) }
  let(:agent_bot) { create(:agent_bot, account: account) }
  let(:path) { "/api/v1/accounts/#{account.id}/conversations/#{conversation.display_id}/mail_drafts" }
  let(:estimate_params) do
    {
      kind: 'estimate', to_email: 'jane@acme.test', subject: 'Your ZenSpace estimate: $4,200', estimate_headline: '$4,200',
      rendered_html: '<p>Estimate</p>', rendered_text: 'Estimate', source_key: 'estimate:abc:call-1:jane@acme.test',
      pdf_base64: Base64.strict_encode64('%PDF-1.4 test'), pdf_filename: 'ZenSpace estimate.pdf'
    }
  end

  it 'lets the agent bot file a draft, with its PDF, and tells the team' do
    post path, params: estimate_params, headers: { api_access_token: agent_bot.access_token.token }, as: :json

    expect(response).to have_http_status(:created)
    draft = conversation.mail_drafts.last
    expect(response.parsed_body).to include('code' => draft.code, 'already_queued' => false)
    expect(draft).to have_attributes(kind: 'estimate', status: 'pending', estimate_headline: '$4,200')
    expect(draft.pdf.download).to eq('%PDF-1.4 test')
    expect(conversation.reload).to be_open
    expect(conversation.messages.where(private: true).last.content).to include("/send #{draft.code}")
  end

  it 'joins the same request when it is already waiting' do
    existing = create(:mail_draft, :estimate, conversation: conversation, source_key: estimate_params[:source_key])

    post path, params: estimate_params, headers: { api_access_token: agent_bot.access_token.token }, as: :json

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to include('code' => existing.code, 'already_queued' => true)
    expect(conversation.mail_drafts.count).to eq(1)
  end

  it 'rejects an invalid draft' do
    post path, params: { kind: 'chat', to_email: 'jane@acme.test', subject: 'Hi there' },
               headers: { api_access_token: agent_bot.access_token.token }, as: :json

    expect(response).to have_http_status(:unprocessable_content)
  end
end

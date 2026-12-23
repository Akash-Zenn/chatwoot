require 'rails_helper'

RSpec.describe 'MCP server', type: :request do
  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account) }
  let(:other_inbox) { create(:inbox, account: account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:contact) { create(:contact, account: account, name: 'Jane Doe', email: 'jane@acme.test') }
  let!(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact) }
  let!(:hidden_conversation) { create(:conversation, account: account, inbox: other_inbox, contact: contact) }
  let(:tools) { Mcp::Tools.names }
  let(:mcp_token) { create(:mcp_token, account: account, user: agent, tools: tools) }
  let(:headers) { { 'Authorization' => "Bearer #{mcp_token.plain_token}" } }

  before { create(:inbox_member, user: agent, inbox: inbox) }

  def rpc(method, params = {}, id: 1)
    post '/mcp', params: { jsonrpc: '2.0', id: id, method: method, params: params }.to_json,
                 headers: headers.merge('Content-Type' => 'application/json')
    response.parsed_body
  end

  def call_tool(name, arguments = {})
    rpc('tools/call', { name: name, arguments: arguments })['result']
  end

  describe 'authentication' do
    it 'refuses a request without a token' do
      post '/mcp', params: { jsonrpc: '2.0', id: 1, method: 'ping' }.to_json, headers: { 'Content-Type' => 'application/json' }

      expect(response).to have_http_status(:unauthorized)
      expect(response.headers['WWW-Authenticate']).to include('Bearer')
    end

    it 'refuses a revoked token' do
      mcp_token.revoke!

      rpc('ping')

      expect(response).to have_http_status(:unauthorized)
    end

    it 'refuses an ordinary Chatwoot access token' do
      post '/mcp', params: { jsonrpc: '2.0', id: 1, method: 'ping' }.to_json,
                   headers: { 'Authorization' => "Bearer #{agent.access_token.token}", 'Content-Type' => 'application/json' }

      expect(response).to have_http_status(:unauthorized)
    end

    it 'refuses browsers from other sites' do
      post '/mcp', params: { jsonrpc: '2.0', id: 1, method: 'ping' }.to_json,
                   headers: headers.merge('Origin' => 'https://evil.test', 'Content-Type' => 'application/json')

      expect(response).to have_http_status(:forbidden)
    end

    it 'records when the token was last used' do
      rpc('ping')

      expect(mcp_token.reload.last_used_at).to be_present
    end
  end

  describe 'protocol' do
    it 'initializes with the version the client asks for' do
      result = rpc('initialize', { protocolVersion: '2025-06-18', capabilities: {}, clientInfo: { name: 'test', version: '1' } })['result']

      expect(result).to include('protocolVersion' => '2025-06-18', 'capabilities' => { 'tools' => { 'listChanged' => false } })
      expect(result['serverInfo']).to include('name' => 'chatwoot')
    end

    it 'accepts notifications without a response' do
      post '/mcp', params: { jsonrpc: '2.0', method: 'notifications/initialized' }.to_json,
                   headers: headers.merge('Content-Type' => 'application/json')

      expect(response).to have_http_status(:accepted)
      expect(response.body).to be_empty
    end

    it 'answers a body that is not JSON with a parse error' do
      post '/mcp', params: '{nope', headers: headers.merge('Content-Type' => 'application/json')

      expect(response).to have_http_status(:bad_request)
      expect(response.parsed_body.dig('error', 'code')).to eq(-32_700)
    end

    it 'answers an unknown method with an error' do
      expect(rpc('resources/list').dig('error', 'code')).to eq(-32_601)
    end

    it 'has no stream to open' do
      get '/mcp', headers: headers

      expect(response).to have_http_status(:method_not_allowed)
      expect(response.headers['Allow']).to eq('POST')
    end
  end

  describe 'tool permissions' do
    let(:tools) { %w[list_conversations] }

    it 'lists only the tools the token allows' do
      names = rpc('tools/list').dig('result', 'tools').pluck('name')

      expect(names).to eq(%w[list_conversations])
    end

    it 'refuses to call another tool' do
      body = rpc('tools/call', { name: 'get_contact', arguments: { contact_id: contact.id } })

      expect(body.dig('error', 'code')).to eq(-32_602)
      expect(body['result']).to be_nil
    end
  end

  describe 'list_conversations' do
    it 'lists only conversations the team member can see' do
      result = call_tool('list_conversations', { status: 'all' })

      ids = result.dig('structuredContent', 'conversations').pluck('id')
      expect(ids).to eq([conversation.display_id])
      expect(result['isError']).to be(false)
      expect(result.dig('structuredContent', 'conversations', 0, 'url')).to end_with("/conversations/#{conversation.display_id}")
    end

    it 'filters by assignee' do
      conversation.update!(assignee: agent)
      create(:conversation, account: account, inbox: inbox)

      result = call_tool('list_conversations', { assignee: 'me' })

      expect(result.dig('structuredContent', 'conversations').pluck('id')).to eq([conversation.display_id])
    end

    it 'explains an invalid filter' do
      result = call_tool('list_conversations', { status: 'archived' })

      expect(result['isError']).to be(true)
      expect(result.dig('content', 0, 'text')).to include('status must be one of')
    end
  end

  describe 'get_conversation' do
    it 'reads a visible conversation with its messages and private notes' do
      create(:message, conversation: conversation, account: account, inbox: inbox, content: 'Do you have 4-seaters?', message_type: :incoming)
      create(:message, conversation: conversation, account: account, inbox: inbox, content: 'Hot lead', private: true, sender: agent)

      result = call_tool('get_conversation', { conversation_id: conversation.display_id })

      messages = result.dig('structuredContent', 'messages')
      expect(messages.pluck('content')).to include('Do you have 4-seaters?', 'Hot lead')
      expect(messages.find { |message| message['content'] == 'Hot lead' }).to include('type' => 'private_note', 'sender' => agent.available_name)
    end

    it 'does not read a conversation in an inbox the team member is not in' do
      result = call_tool('get_conversation', { conversation_id: hidden_conversation.display_id })

      expect(result['isError']).to be(true)
      expect(result.to_json).not_to include(hidden_conversation.uuid)
    end
  end

  describe 'contacts' do
    it 'finds contacts by email and shows only their visible conversations' do
      found = call_tool('search_contacts', { query: 'acme.test' })
      expect(found.dig('structuredContent', 'contacts').pluck('id')).to eq([contact.id])

      details = call_tool('get_contact', { contact_id: contact.id })
      expect(details.dig('structuredContent', 'conversations').pluck('id')).to eq([conversation.display_id])
    end

    it 'treats search wildcards as plain text' do
      result = call_tool('search_contacts', { query: '%%' })

      expect(result.dig('structuredContent', 'contacts')).to eq([])
    end
  end

  describe 'mail drafts' do
    let!(:visible_draft) { create(:mail_draft, conversation: conversation) }
    let!(:sent_draft) { create(:mail_draft, conversation: conversation, status: :sent, subject: 'Already sent') }

    before { create(:mail_draft, conversation: hidden_conversation) }

    it 'lists only drafts in visible conversations, filtered by status' do
      result = call_tool('list_mail_drafts', { status: 'pending' })

      expect(result.dig('structuredContent', 'mail_drafts').pluck('id')).to eq([visible_draft.id])
    end

    it 'reads a draft by its code' do
      result = call_tool('get_mail_draft', { code: sent_draft.code })

      expect(result['structuredContent']).to include('id' => sent_draft.id, 'subject' => 'Already sent', 'message' => sent_draft.message)
    end
  end
end

require 'rails_helper'

RSpec.describe 'MCP activity tools', type: :request do
  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account) }
  let(:other_inbox) { create(:inbox, account: account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:contact) { create(:contact, account: account, name: 'Jane Doe') }
  let!(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact, assignee: agent) }
  let!(:hidden_conversation) { create(:conversation, account: account, inbox: other_inbox) }
  let(:mcp_token) { create(:mcp_token, account: account, user: agent, tools: Mcp::Tools.names) }

  before { create(:inbox_member, user: agent, inbox: inbox) }

  def call_tool(name, arguments = {})
    post '/mcp', params: { jsonrpc: '2.0', id: 1, method: 'tools/call', params: { name: name, arguments: arguments } }.to_json,
                 headers: { 'Authorization' => "Bearer #{mcp_token.plain_token}", 'Content-Type' => 'application/json' }
    response.parsed_body['result']
  end

  describe 'get_activity_feed' do
    before do
      create(:message, conversation: conversation, account: account, inbox: inbox, message_type: :incoming, content: 'Need 4 pods')
      create(:message, conversation: conversation, account: account, inbox: inbox, private: true, sender: agent, content: 'Call them')
      create(:message, conversation: hidden_conversation, account: account, inbox: other_inbox, message_type: :incoming, content: 'Secret')
      create(:mail_draft, conversation: conversation, subject: 'Your POD options')
    end

    it 'lists recent events in visible conversations, newest first' do
      events = call_tool('get_activity_feed').dig('structuredContent', 'events')

      expect(events.pluck('text')).to include('Need 4 pods', 'Call them', a_string_including('Your POD options'))
      expect(events.pluck('text')).not_to include('Secret')
      expect(events.pluck('at')).to eq(events.pluck('at').sort.reverse)
      note = events.find { |event| event['text'] == 'Call them' }
      expect(note).to include('kind' => 'private_note', 'by' => agent.available_name, 'contact' => 'Jane Doe')
    end

    it 'filters by kind' do
      events = call_tool('get_activity_feed', { kinds: ['customer_message'] }).dig('structuredContent', 'events')

      expect(events.pluck('kind').uniq).to eq(['customer_message'])
    end

    it 'leaves out events before the period' do
      travel_to(3.days.from_now) do
        expect(call_tool('get_activity_feed', { period: 'today' }).dig('structuredContent', 'events')).to eq([])
      end
    end

    it 'refuses an unknown kind' do
      result = call_tool('get_activity_feed', { kinds: ['tweets'] })

      expect(result['isError']).to be(true)
    end
  end

  describe 'get_summary' do
    before do
      create(:message, conversation: conversation, account: account, inbox: inbox, message_type: :incoming)
      create(:reporting_event, account: account, inbox: inbox, conversation: conversation, user: agent, name: 'first_response', value: 120)
      create(:reporting_event, account: account, inbox: inbox, conversation: conversation, user: agent, name: 'first_response', value: 240)
      create(:reporting_event, account: account, inbox: other_inbox, conversation: hidden_conversation, name: 'first_response', value: 6000)
      create(:reporting_event, account: account, inbox: inbox, conversation: conversation, user: agent, name: 'conversation_resolved', value: 600)
      conversation.update_labels(%w[lead])
      conversation.update!(waiting_since: 1.hour.ago)
    end

    it 'counts the period in visible conversations only' do
      summary = call_tool('get_summary', { period: 'last_24_hours' })['structuredContent']

      expect(summary['conversations']).to include('new' => 1, 'resolved' => 1)
      expect(summary['times_in_minutes']).to include('first_response' => 3.0, 'resolution' => 10.0)
      expect(summary['labels_on_new_conversations']).to eq('lead' => 1)
      expect(summary['now']).to include('open' => 1, 'waiting_for_reply' => 1)
      expect(summary.dig('now', 'longest_waiting').pluck('id')).to eq([conversation.display_id])
    end

    it 'reads a custom period' do
      summary = call_tool('get_summary', { from: 2.days.from_now.iso8601, to: 3.days.from_now.iso8601 })['structuredContent']

      expect(summary['conversations']['new']).to eq(0)
      expect(summary['times_in_minutes']['first_response']).to be_nil
    end

    it 'refuses a period longer than the limit' do
      result = call_tool('get_summary', { from: 1.year.ago.iso8601 })

      expect(result['isError']).to be(true)
      expect(result.dig('content', 0, 'text')).to include('at most 92 days')
    end
  end

  describe 'get_team_status' do
    it 'lists members with their open and resolved conversations' do
      admin = create(:user, account: account, role: :administrator)
      create(:reporting_event, account: account, inbox: inbox, conversation: conversation, user: agent, name: 'conversation_resolved')

      members = call_tool('get_team_status').dig('structuredContent', 'members')

      expect(members.pluck('name')).to eq([agent, admin].map(&:available_name).sort_by(&:downcase))
      expect(members.find { |member| member['id'] == agent.id }).to include('role' => 'agent', 'open_conversations' => 1, 'resolved_in_period' => 1)
      expect(members.find { |member| member['id'] == admin.id }).to include('role' => 'administrator', 'open_conversations' => 0)
    end
  end
end

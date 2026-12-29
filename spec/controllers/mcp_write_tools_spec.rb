require 'rails_helper'

RSpec.describe 'MCP write tools', type: :request do
  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account) }
  let(:other_inbox) { create(:inbox, account: account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:teammate) { create(:user, account: account, role: :agent) }
  let!(:conversation) { create(:conversation, account: account, inbox: inbox) }
  let!(:hidden_conversation) { create(:conversation, account: account, inbox: other_inbox) }
  let(:tools) { Mcp::Tools.names }
  let(:mcp_token) { create(:mcp_token, account: account, user: agent, tools: tools) }

  before { create(:inbox_member, user: agent, inbox: inbox) }

  def call_tool(name, arguments = {})
    post '/mcp', params: { jsonrpc: '2.0', id: 1, method: 'tools/call', params: { name: name, arguments: arguments } }.to_json,
                 headers: { 'Authorization' => "Bearer #{mcp_token.plain_token}", 'Content-Type' => 'application/json' }
    response.parsed_body['result'] || response.parsed_body
  end

  def error_text(result)
    expect(result['isError']).to be(true)
    result.dig('content', 0, 'text')
  end

  it 'marks tools that change data in tools/list' do
    post '/mcp', params: { jsonrpc: '2.0', id: 1, method: 'tools/list' }.to_json,
                 headers: { 'Authorization' => "Bearer #{mcp_token.plain_token}", 'Content-Type' => 'application/json' }
    annotations = response.parsed_body.dig('result', 'tools').to_h { |tool| [tool['name'], tool['annotations']] }

    expect(annotations['list_conversations']).to include('readOnlyHint' => true)
    expect(annotations['reply_to_conversation']).to include('readOnlyHint' => false, 'destructiveHint' => false, 'openWorldHint' => true)
    expect(annotations['discard_mail_draft']).to include('readOnlyHint' => false, 'destructiveHint' => true)
  end

  describe 'reply_to_conversation' do
    it 'sends a reply as the team member' do
      result = call_tool('reply_to_conversation', { conversation_id: conversation.display_id, message: 'We have 4-seaters in Berlin.' })

      message = conversation.messages.last
      expect(message).to have_attributes(content: 'We have 4-seaters in Berlin.', message_type: 'outgoing', private: false, sender: agent)
      expect(result.dig('structuredContent', 'sent', 'type')).to eq('outgoing')
    end

    it 'cannot reach a conversation the team member cannot see' do
      result = call_tool('reply_to_conversation', { conversation_id: hidden_conversation.display_id, message: 'Hi' })

      expect(error_text(result)).to include("No conversation #{hidden_conversation.display_id}")
      expect(hidden_conversation.messages.count).to eq(0)
    end

    context 'when the token was not given the tool' do
      let(:tools) { %w[get_conversation] }

      it 'refuses it' do
        result = call_tool('reply_to_conversation', { conversation_id: conversation.display_id, message: 'Hi' })

        expect(result.dig('error', 'code')).to eq(-32_602)
        expect(conversation.messages.count).to eq(0)
      end
    end
  end

  describe 'add_private_note' do
    it 'adds a note only the team sees' do
      call_tool('add_private_note', { conversation_id: conversation.display_id, note: 'Big budget, call today' })

      expect(conversation.messages.last).to have_attributes(content: 'Big budget, call today', private: true, sender: agent)
    end
  end

  describe 'assign_conversation' do
    it 'assigns a team member and a team, and unassigns' do
      team = create(:team, account: account)

      call_tool('assign_conversation', { conversation_id: conversation.display_id, assignee_id: teammate.id, team_id: team.id })
      expect(conversation.reload).to have_attributes(assignee: teammate, team: team)

      call_tool('assign_conversation', { conversation_id: conversation.display_id, assignee_id: nil })
      expect(conversation.reload).to have_attributes(assignee: nil, team: team)
    end

    it 'refuses someone outside the account' do
      outsider = create(:user, account: create(:account))

      result = call_tool('assign_conversation', { conversation_id: conversation.display_id, assignee_id: outsider.id })

      expect(error_text(result)).to include("No team member #{outsider.id}")
      expect(conversation.reload.assignee).to be_nil
    end
  end

  describe 'update_conversation_status' do
    it 'resolves a conversation' do
      call_tool('update_conversation_status', { conversation_id: conversation.display_id, status: 'resolved' })

      expect(conversation.reload.status).to eq('resolved')
    end

    it 'takes a conversation over when an agent opens it' do
      conversation.update!(status: :pending)

      call_tool('update_conversation_status', { conversation_id: conversation.display_id, status: 'open' })

      expect(conversation.reload).to have_attributes(status: 'open', assignee: agent)
    end

    context 'when the token belongs to an administrator' do
      let(:agent) { create(:user, account: account, role: :administrator) }

      it 'assigns them a conversation nobody owns' do
        conversation.update!(status: :pending)

        call_tool('update_conversation_status', { conversation_id: conversation.display_id, status: 'open' })

        expect(conversation.reload).to have_attributes(status: 'open', assignee: agent)
      end

      it 'keeps the owner of a conversation they reopen' do
        create(:inbox_member, user: teammate, inbox: inbox)
        conversation.update!(status: :resolved, assignee: teammate)

        call_tool('update_conversation_status', { conversation_id: conversation.display_id, status: 'open' })

        expect(conversation.reload).to have_attributes(status: 'open', assignee: teammate)
      end
    end

    it 'snoozes until a time' do
      until_time = 2.days.from_now.change(usec: 0)

      call_tool('update_conversation_status', { conversation_id: conversation.display_id, status: 'snoozed', snoozed_until: until_time.iso8601 })

      expect(conversation.reload).to have_attributes(status: 'snoozed', snoozed_until: until_time)
    end

    it 'refuses a snooze in the past' do
      result = call_tool('update_conversation_status',
                         { conversation_id: conversation.display_id, status: 'snoozed', snoozed_until: 1.day.ago.iso8601 })

      expect(error_text(result)).to include('future')
      expect(conversation.reload.status).to eq('open')
    end
  end

  describe 'update_labels' do
    before do
      create(:label, account: account, title: 'lead')
      create(:label, account: account, title: 'vip')
      conversation.update_labels(%w[vip])
    end

    it 'adds and removes account labels' do
      result = call_tool('update_labels', { conversation_id: conversation.display_id, add: ['lead'], remove: ['vip'] })

      expect(result.dig('structuredContent', 'labels')).to eq(['lead'])
      expect(conversation.reload.label_list).to eq(['lead'])
    end

    it 'refuses labels the account does not have' do
      result = call_tool('update_labels', { conversation_id: conversation.display_id, add: ['urgent'] })

      expect(error_text(result)).to include('Unknown labels: urgent')
      expect(conversation.reload.label_list).to eq(['vip'])
    end
  end

  describe 'mail drafts' do
    let!(:draft) { create(:mail_draft, conversation: conversation) }
    let(:resend_env) { { RESEND_API_KEY: 're_test', MAIL_DRAFTS_FROM: 'ZenSpace Events <events@zenspace.test>' } }

    it 'sends a draft with a new subject, as the team member' do
      resend = stub_request(:post, MailDrafts::ResendClient::ENDPOINT)
               .with { |request| JSON.parse(request.body)['subject'] == 'Your quote' }
               .to_return(status: 200, body: { id: 'resend-1' }.to_json, headers: { 'Content-Type' => 'application/json' })

      result = with_modified_env(**resend_env) do
        call_tool('send_mail_draft', { code: draft.code, subject: 'Your quote' })
      end

      expect(resend).to have_been_requested
      expect(draft.reload).to have_attributes(status: 'sent', decided_by: agent, subject: 'Your quote')
      expect(result.dig('structuredContent', 'status')).to eq('sent')
    end

    it 'explains why an email that is not waiting cannot be sent' do
      draft.update!(status: :discarded)

      expect(error_text(call_tool('send_mail_draft', { id: draft.id }))).to include("isn't waiting")
    end

    it 'refuses to change an estimate\'s text' do
      estimate = create(:mail_draft, :estimate, conversation: conversation)

      expect(error_text(call_tool('send_mail_draft', { id: estimate.id, message: 'New text' }))).to include("can't be changed")
      expect(estimate.reload.status).to eq('pending')
    end

    it 'discards a draft' do
      call_tool('discard_mail_draft', { code: draft.code })

      expect(draft.reload).to have_attributes(status: 'discarded', decided_by: agent)
    end
  end
end

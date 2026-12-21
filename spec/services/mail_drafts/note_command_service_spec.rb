require 'rails_helper'

RSpec.describe MailDrafts::NoteCommandService do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :administrator) }
  let(:conversation) { create(:conversation, account: account) }
  let!(:draft) { create(:mail_draft, conversation: conversation) }
  let(:resend_env) { { RESEND_API_KEY: 're_test', MAIL_DRAFTS_FROM: 'ZenSpace Events <events@zenspace.test>' } }

  def note(content, sender: agent, private: true)
    create(:message, conversation: conversation, account: account, inbox: conversation.inbox,
                     message_type: :outgoing, private: private, sender: sender, content: content)
  end

  it 'sends the only waiting draft with the new text written below /send' do
    resend = stub_request(:post, MailDrafts::ResendClient::ENDPOINT)
             .with { |request| JSON.parse(request.body)['text'].include?('Updated text') }
             .to_return(status: 200, body: { id: 'resend-1' }.to_json, headers: { 'Content-Type' => 'application/json' })

    with_modified_env(**resend_env) { described_class.new(message: note("/send #{draft.code}\nUpdated text")).perform }

    expect(resend).to have_been_requested
    expect(draft.reload).to have_attributes(status: 'sent', message: 'Updated text', decided_by: agent)
  end

  it 'discards a draft by its code' do
    described_class.new(message: note("/discard #{draft.code}")).perform

    expect(draft.reload).to be_discarded
  end

  it 'asks which one when several are waiting' do
    second = create(:mail_draft, conversation: conversation)

    described_class.new(message: note('/send')).perform

    expect(draft.reload).to be_pending
    expect(conversation.messages.last.content).to include(draft.code, second.code)
  end

  it 'ignores public replies and notes that are not commands' do
    expect(described_class.command?(note('/send', private: false))).to be(false)
    expect(described_class.command?(note('please /send it'))).to be(false)
  end
end

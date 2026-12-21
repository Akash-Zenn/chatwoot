require 'rails_helper'

RSpec.describe MailDraftsListener do
  let(:listener) { described_class.instance }
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :administrator) }
  let(:conversation) { create(:conversation, account: account) }
  let!(:draft) { create(:mail_draft, conversation: conversation) }

  def event_for(content, sender: agent)
    message = create(:message, conversation: conversation, account: account, inbox: conversation.inbox,
                               message_type: :outgoing, private: true, sender: sender, content: content)
    Events::Base.new('message.created', Time.zone.now, message: message)
  end

  it "carries out a rep's /discard note" do
    listener.message_created(event_for("/discard #{draft.code}"))

    expect(draft.reload).to be_discarded
  end

  it 'leaves the draft alone for notes a bot wrote' do
    listener.message_created(event_for("/discard #{draft.code}", sender: create(:agent_bot, account: account)))

    expect(draft.reload).to be_pending
  end
end

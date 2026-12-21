FactoryBot.define do
  factory :mail_draft do
    conversation
    account { conversation.account }
    kind { 'chat' }
    to_email { 'jane@acme.test' }
    subject { 'ZenSpace Events: Your POD options' }
    message { "Here are the PODs we discussed.\n\nNext step: confirm the dates." }
    customer_name { 'Jane Doe' }

    trait :estimate do
      kind { 'estimate' }
      message { nil }
      estimate_headline { '$4,200' }
      rendered_html { '<p>Your estimate</p>' }
      rendered_text { 'Your estimate' }
    end
  end
end

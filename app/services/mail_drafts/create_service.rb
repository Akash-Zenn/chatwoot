# Files a draft from the ZenSpace chat agent: saves it (or finds the same request already waiting,
# by source_key), tells the team with a private note and opens the conversation so it shows up.
class MailDrafts::CreateService
  CHAT_INTRO = '**The AI drafted an email to the customer.** It goes out only once you approve it.'.freeze
  ESTIMATE_INTRO = '**The customer asked for their estimate by email.** It goes out with the PDF once you approve it.'.freeze

  pattr_initialize [:conversation!, :params!]

  # Returns [draft, already_queued].
  def perform
    existing = find_open_request
    return [existing, true] if existing

    draft = MailDraft.create!(params.except(:pdf_base64, :pdf_filename).merge(account_id: conversation.account_id, conversation: conversation))
    attach_pdf(draft)
    MailDrafts::NoteService.new(conversation: conversation).post(note(draft))
    conversation.open! unless conversation.open?
    [draft, false]
  end

  private

  def find_open_request
    return if params[:source_key].blank?

    conversation.mail_drafts.open_requests.find_by(source_key: params[:source_key])
  end

  def attach_pdf(draft)
    return if params[:pdf_base64].blank?

    draft.pdf.attach(
      io: StringIO.new(Base64.strict_decode64(params[:pdf_base64])),
      filename: params[:pdf_filename].presence || 'estimate.pdf',
      content_type: 'application/pdf'
    )
  end

  def note(draft)
    [
      draft.chat? ? CHAT_INTRO : ESTIMATE_INTRO,
      '',
      "**To:** #{draft.to_email}",
      "**Subject:** #{draft.subject}",
      draft.estimate_headline.present? ? "**Estimate:** #{draft.estimate_headline}" : nil,
      *message_lines(draft),
      '',
      "Review, edit and send it on the **Mail** page, or write a private note `/send #{draft.code}` (or `/discard #{draft.code}`)."
    ].compact.join("\n")
  end

  def message_lines(draft)
    return [] unless draft.chat?

    ['', *draft.message.split("\n").map { |line| "> #{line}" }]
  end
end

# The email a draft sends: a chat draft's message in the ZenSpace template, or the estimate email
# the chat agent rendered, with its PDF. Files a rep attached go out with either.
class MailDrafts::EmailBuilder
  CLOSING = 'Questions, or ready to book? Just reply to this email and the ZenSpace team will help.'.freeze
  FOOTER = 'You received this email because you asked the ZenSpace Events assistant to send it.'.freeze

  pattr_initialize [:mail_draft!]

  def build
    mail_draft.chat? ? chat_email : estimate_email
  end

  private

  def chat_email
    locals = {
      greeting: mail_draft.greeting_name ? "Hi #{mail_draft.greeting_name}," : 'Hi there,',
      paragraphs: mail_draft.message.gsub(/\r\n?/, "\n").split(/\n\s*\n/).map(&:strip).compact_blank
    }
    {
      subject: mail_draft.subject,
      html: ApplicationController.render(template: 'mail_drafts/chat_email', formats: [:html], layout: false, locals: locals),
      text: chat_text(locals),
      attachments: rep_files
    }
  end

  def chat_text(locals)
    [locals[:greeting], '', *locals[:paragraphs].flat_map { |paragraph| [paragraph, ''] }, CLOSING, 'ZenSpace Events', '', FOOTER].join("\n")
  end

  def estimate_email
    {
      subject: mail_draft.subject,
      html: mail_draft.rendered_html,
      text: mail_draft.rendered_text,
      attachments: (mail_draft.pdf.attached? ? [attachment(mail_draft.pdf)] : []) + rep_files
    }
  end

  def rep_files
    mail_draft.files.map { |file| attachment(file) }
  end

  def attachment(file)
    { filename: file.filename.to_s, content: Base64.strict_encode64(file.download) }
  end
end

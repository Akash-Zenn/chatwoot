# Sends one email through Resend's REST API (https://resend.com/docs/api-reference/emails/send-email)
# for MailDrafts::DeliverService.
#
#   RESEND_API_KEY         required
#   MAIL_DRAFTS_FROM       required: the sender, on a domain verified in Resend,
#                          e.g. "ZenSpace Events <events@zenspace.io>"
#   MAIL_DRAFTS_REPLY_TO   optional: where customers' replies go
#   MAIL_DRAFTS_BCC        optional: comma-separated copies for the team
class MailDrafts::ResendClient
  ENDPOINT = 'https://api.resend.com/emails'.freeze
  TIMEOUT_SECONDS = 20

  class NotConfiguredError < StandardError; end

  class DeliveryError < StandardError
    attr_reader :status

    def initialize(message, status:)
      super(message)
      @status = status
    end

    # Resend refused the address itself; sending again won't help.
    def refused?
      status == 422
    end
  end

  def self.configured?
    ENV.fetch('RESEND_API_KEY', '').present? && ENV.fetch('MAIL_DRAFTS_FROM', '').present?
  end

  def initialize
    raise NotConfiguredError, 'RESEND_API_KEY and MAIL_DRAFTS_FROM must be set to send emails.' unless self.class.configured?

    @api_key = ENV.fetch('RESEND_API_KEY')
  end

  # Sends `email` ({ subject:, html:, text:, attachments: [{ filename:, content: base64 }] }) to `to`.
  # Returns Resend's id for it.
  def deliver(to:, email:, idempotency_key:)
    response = HTTParty.post(
      ENDPOINT,
      headers: headers(idempotency_key),
      body: body(to, email).to_json,
      timeout: TIMEOUT_SECONDS
    )
    payload = response.parsed_response.is_a?(Hash) ? response.parsed_response : {}
    return payload['id'] if response.success?

    raise DeliveryError.new("Resend refused the email (#{response.code}): #{payload['message']}", status: response.code)
  rescue HTTParty::Error, SocketError, Errno::ECONNREFUSED, Net::OpenTimeout, Net::ReadTimeout => e
    raise DeliveryError.new("Couldn't reach Resend (#{e.class.name}).", status: 503)
  end

  private

  def headers(idempotency_key)
    {
      'Authorization' => "Bearer #{@api_key}",
      'Content-Type' => 'application/json',
      # Resend ignores a repeat with the same key for 24 hours, so a retried send goes out once.
      'Idempotency-Key' => idempotency_key
    }
  end

  def body(to, email)
    {
      from: ENV.fetch('MAIL_DRAFTS_FROM'),
      to: [to],
      subject: email[:subject],
      html: email[:html],
      text: email[:text],
      reply_to: list('MAIL_DRAFTS_REPLY_TO').presence,
      bcc: list('MAIL_DRAFTS_BCC').presence,
      attachments: email[:attachments].presence
    }.compact
  end

  def list(name)
    ENV.fetch(name, '').split(',').map(&:strip).compact_blank
  end
end

# An email to a web chat customer that waits for a person on the team before it goes out. The
# ZenSpace chat agent files it (Api::V1::Accounts::Conversations::MailDraftsController): a follow-up
# its assistant wrote (kind chat), or an estimate the customer asked for (kind estimate, rendered by
# the agent with the PDF attached). Reps review, edit and send it on the Mail page, or with a
# private note /send <code> or /discard <code> in its conversation (MailDrafts::NoteCommandService).
# On the Mail page they can also change who it goes to, copy others (CC/BCC) and attach files.
class MailDraft < ApplicationRecord
  CODE_ALPHABET = 'abcdefghjkmnpqrstuvwxyz23456789'.chars.freeze
  CODE_LENGTH = 5
  SUBJECT_LENGTH = (3..150)
  MESSAGE_MAX_LENGTH = 5000
  # The Mail page lists at most this many, newest first.
  LIST_LIMIT = 300
  # Per list of copies (CC, BCC). Resend takes 50 recipients in all.
  COPIES_LIMIT = 20
  FILES_LIMIT = 10
  # Files in one email, the estimate PDF included. Resend takes 40 MB once they are base64
  # encoded, which grows them by a third.
  FILES_MAX_BYTES = 25.megabytes

  belongs_to :account
  belongs_to :conversation
  belongs_to :decided_by, class_name: 'User', optional: true
  has_one_attached :pdf
  # Files a rep attached on the Mail page; they go out with the email.
  has_many_attached :files

  enum :status, { pending: 0, sending: 1, sent: 2, discarded: 3, failed: 4 }
  enum :kind, { chat: 'chat', estimate: 'estimate' }, validate: true

  validates :to_email, presence: true, format: { with: Devise.email_regexp }
  validates :subject, presence: true, length: { in: SUBJECT_LENGTH }
  validates :message, presence: true, length: { maximum: MESSAGE_MAX_LENGTH }, if: :chat?
  # An estimate's email is built from the estimate, so it has no message to edit.
  validates :message, absence: true, if: :estimate?
  validates :rendered_html, :rendered_text, presence: true, if: :estimate?
  validates :code, presence: true, uniqueness: { scope: :account_id }
  validate :copies_are_emails
  validate :files_fit
  validate :conversation_in_account

  before_validation :assign_code, on: :create
  before_validation :tidy_recipients

  scope :latest, -> { order(created_at: :desc).limit(LIST_LIMIT) }
  # Waiting or being sent: a second request for the same thing joins it instead of queueing another.
  scope :open_requests, -> { where(status: [:pending, :sending]) }

  # The customer's first name for the greeting, if known.
  def greeting_name
    (customer_name.presence || conversation.contact&.name).to_s.split.first
  end

  private

  # Trims every address and drops blanks, repeats, and copies of an address already on the email.
  def tidy_recipients
    self.to_email = to_email.to_s.strip
    seen = [to_email.downcase]
    self.cc_emails = unique_addresses(cc_emails, seen)
    self.bcc_emails = unique_addresses(bcc_emails, seen)
  end

  def unique_addresses(addresses, seen)
    Array(addresses).map { |address| address.to_s.strip }.compact_blank.select do |address|
      next false if seen.include?(address.downcase)

      seen << address.downcase
    end
  end

  def copies_are_emails
    { 'CC' => cc_emails, 'BCC' => bcc_emails }.each do |label, addresses|
      invalid = addresses.grep_v(Devise.email_regexp)
      errors.add(:base, "#{label} has an invalid address: #{invalid.join(', ')}") if invalid.any?
      errors.add(:base, "#{label} can have up to #{COPIES_LIMIT} addresses") if addresses.size > COPIES_LIMIT
    end
  end

  def files_fit
    errors.add(:base, "An email can have up to #{FILES_LIMIT} attached files") if files.size > FILES_LIMIT
    total = files.sum { |file| file.blob.byte_size } + (pdf.attached? ? pdf.blob.byte_size : 0)
    return if total <= FILES_MAX_BYTES

    errors.add(:base, "The attached files add up to more than #{FILES_MAX_BYTES / 1.megabyte} MB, the most an email can carry")
  end

  def assign_code
    self.code ||= loop do
      candidate = Array.new(CODE_LENGTH) { CODE_ALPHABET.sample }.join
      break candidate unless MailDraft.exists?(account_id: account_id, code: candidate)
    end
  end

  def conversation_in_account
    errors.add(:conversation, 'must belong to the account') if conversation && conversation.account_id != account_id
  end
end

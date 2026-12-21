# An email to a web chat customer that waits for a person on the team before it goes out. The
# ZenSpace chat agent files it (Api::V1::Accounts::Conversations::MailDraftsController): a follow-up
# its assistant wrote (kind chat), or an estimate the customer asked for (kind estimate, rendered by
# the agent with the PDF attached). Reps review, edit and send it on the Mail page, or with a
# private note /send <code> or /discard <code> in its conversation (MailDrafts::NoteCommandService).
class MailDraft < ApplicationRecord
  CODE_ALPHABET = 'abcdefghjkmnpqrstuvwxyz23456789'.chars.freeze
  CODE_LENGTH = 5
  SUBJECT_LENGTH = (3..150)
  MESSAGE_MAX_LENGTH = 5000
  # The Mail page lists at most this many, newest first.
  LIST_LIMIT = 300

  belongs_to :account
  belongs_to :conversation
  belongs_to :decided_by, class_name: 'User', optional: true
  has_one_attached :pdf

  enum :status, { pending: 0, sending: 1, sent: 2, discarded: 3, failed: 4 }
  enum :kind, { chat: 'chat', estimate: 'estimate' }, validate: true

  validates :to_email, presence: true, format: { with: Devise.email_regexp }
  validates :subject, presence: true, length: { in: SUBJECT_LENGTH }
  validates :message, presence: true, length: { maximum: MESSAGE_MAX_LENGTH }, if: :chat?
  # An estimate's email is built from the estimate, so it has no message to edit.
  validates :message, absence: true, if: :estimate?
  validates :rendered_html, :rendered_text, presence: true, if: :estimate?
  validates :code, presence: true, uniqueness: { scope: :account_id }
  validate :conversation_in_account

  before_validation :assign_code, on: :create

  scope :latest, -> { order(created_at: :desc).limit(LIST_LIMIT) }
  # Waiting or being sent: a second request for the same thing joins it instead of queueing another.
  scope :open_requests, -> { where(status: [:pending, :sending]) }

  # The customer's first name for the greeting, if known.
  def greeting_name
    (customer_name.presence || conversation.contact&.name).to_s.split.first
  end

  private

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

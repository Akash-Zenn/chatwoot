# == Schema Information
#
# Table name: mcp_tokens
#
#  id            :bigint           not null, primary key
#  expires_at    :datetime
#  last_used_at  :datetime
#  name          :string           not null
#  revoked_at    :datetime
#  token_digest  :string           not null
#  token_hint    :string           not null
#  tools         :string           default([]), not null, is an Array
#  created_at    :datetime         not null
#  updated_at    :datetime         not null
#  account_id    :bigint           not null
#  created_by_id :bigint
#  user_id       :bigint           not null
#
# Indexes
#
#  index_mcp_tokens_on_account_id    (account_id)
#  index_mcp_tokens_on_token_digest  (token_digest) UNIQUE
#  index_mcp_tokens_on_user_id       (user_id)
#
# A token an administrator creates for the account's MCP server (McpController, POST /mcp). It
# acts as one team member (user): the MCP tools see only the conversations that person can see,
# and later write tools act in their name. It can call only the tools listed in `tools`
# (Mcp::Tools::REGISTRY), until it expires (expires_at; null means never) or is revoked.
# An administrator can rename it, change its tools and move its expiry until it is revoked; the
# team member it acts as stays the same.
#
# The token is shown once, when it is created (#plain_token); only its SHA-256 digest is stored.
class McpToken < ApplicationRecord
  PREFIX = 'cwmcp_'.freeze
  NAME_MAX_LENGTH = 100
  # last_used_at is written at most this often, so a busy assistant doesn't write on every call.
  LAST_USED_RESOLUTION = 1.minute

  belongs_to :account
  belongs_to :user
  belongs_to :created_by, class_name: 'User', optional: true

  validates :name, presence: true, length: { maximum: NAME_MAX_LENGTH }
  validates :token_digest, presence: true, uniqueness: true
  validates :token_hint, presence: true
  validate :tools_are_known
  validate :user_in_account
  validate :expires_in_future, if: :will_save_change_to_expires_at?
  validate :unchanged_once_revoked, on: :update

  before_validation :generate_token, on: :create
  before_validation :tidy_tools

  scope :latest, -> { order(created_at: :desc) }

  # The token itself, only on the instance that created it.
  attr_reader :plain_token

  def self.digest(token)
    Digest::SHA256.hexdigest(token.to_s)
  end

  # The usable token for this secret, or nil: unknown, revoked, expired, or its member or account
  # no longer active.
  def self.authenticate(token)
    return if token.blank? || !token.start_with?(PREFIX)

    mcp_token = includes(:account, :user).find_by(token_digest: digest(token))
    mcp_token if mcp_token&.usable?
  end

  def revoked?
    revoked_at.present?
  end

  def expired?
    expires_at.present? && expires_at <= Time.current
  end

  def status
    return 'revoked' if revoked?
    return 'expired' if expired?

    'active'
  end

  def usable?
    !revoked? && !expired? && account_user.present? && account.active?
  end

  # The member's place in the account, or nil once they have been removed from it.
  def account_user
    @account_user ||= AccountUser.find_by(account_id: account_id, user_id: user_id)
  end

  def allows?(tool_name)
    tools.include?(tool_name.to_s)
  end

  def revoke!
    update!(revoked_at: Time.current) unless revoked?
  end

  def record_use!
    return if last_used_at.present? && last_used_at > LAST_USED_RESOLUTION.ago

    update_column(:last_used_at, Time.current) # rubocop:disable Rails/SkipsModelValidations
  end

  private

  def generate_token
    return if token_digest.present?

    @plain_token = "#{PREFIX}#{SecureRandom.base58(32)}"
    self.token_digest = self.class.digest(@plain_token)
    self.token_hint = @plain_token.first(PREFIX.length + 4)
  end

  def tidy_tools
    self.tools = Array(tools).map { |tool| tool.to_s.strip }.compact_blank.uniq
  end

  def tools_are_known
    errors.add(:tools, 'must include at least one tool') if tools.empty?
    unknown = tools - Mcp::Tools.names
    errors.add(:tools, "has unknown tools: #{unknown.join(', ')}") if unknown.any?
  end

  def user_in_account
    return if user_id.blank? || account_id.blank?

    errors.add(:user, 'must be a member of the account') unless AccountUser.exists?(account_id: account_id, user_id: user_id)
  end

  def expires_in_future
    errors.add(:expires_at, 'must be in the future') if expires_at.present? && expires_at <= Time.current
  end

  def unchanged_once_revoked
    errors.add(:base, 'A revoked token cannot be changed') if revoked_at_was.present?
  end
end

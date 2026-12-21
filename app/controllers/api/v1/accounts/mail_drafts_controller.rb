# The Mail page: emails to web chat customers waiting for a person on the team (MailDraft). Lists
# only drafts in conversations the user can see; edits, sends and discards a waiting one.
class Api::V1::Accounts::MailDraftsController < Api::V1::Accounts::BaseController
  before_action :fetch_mail_draft, except: [:index]

  rescue_from MailDrafts::DeliverService::NotPendingError do |error|
    render json: { error: error.message, code: 'not_pending' }, status: :conflict
  end

  rescue_from MailDrafts::ResendClient::NotConfiguredError, MailDrafts::ResendClient::DeliveryError do |error|
    render json: { error: error.message, code: 'delivery_failed' }, status: :bad_gateway
  end

  def index
    conversations = Conversations::PermissionFilterService.new(Current.account.conversations, Current.user, Current.account).perform
    @mail_drafts = MailDraft.where(account_id: Current.account.id, conversation: conversations)
                            .latest
                            .includes(:decided_by, pdf_attachment: :blob, conversation: [:inbox, :assignee, :contact])
  end

  def show
    render :show
  end

  def update
    raise MailDrafts::DeliverService::NotPendingError, "This email isn't waiting any more." unless @mail_draft.pending?

    @mail_draft.update!(edit_params)
    render :show
  end

  def deliver
    MailDrafts::DeliverService.new(mail_draft: @mail_draft, user: Current.user, edits: edit_params).perform
    render :show
  end

  def discard
    MailDrafts::DiscardService.new(mail_draft: @mail_draft, user: Current.user).perform
    render :show
  end

  private

  def fetch_mail_draft
    @mail_draft = MailDraft.where(account_id: Current.account.id).find(params[:id])
    authorize @mail_draft.conversation, :show?
  end

  def edit_params
    params.permit(:subject, :message).to_h.symbolize_keys
  end
end

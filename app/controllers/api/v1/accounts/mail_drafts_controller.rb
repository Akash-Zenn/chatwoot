# The Mail page: emails to web chat customers waiting for a person on the team (MailDraft). Lists
# only drafts in conversations the user can see; edits, sends and discards a waiting one. An edit
# can change the subject, message and recipients (To, CC, BCC) and set the attached files: the
# signed ids of uploads (POST /upload), the whole list each time.
class Api::V1::Accounts::MailDraftsController < Api::V1::Accounts::BaseController
  before_action :fetch_mail_draft, except: [:index]
  before_action :validate_files, only: [:update, :deliver]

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
                            .includes(:decided_by, { pdf_attachment: :blob, files_attachments: :blob },
                                      conversation: [:inbox, :assignee, :contact])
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
    permitted = params.permit(:subject, :message, :to_email, cc_emails: [], bcc_emails: []).to_h.symbolize_keys
    params.key?(:files) ? permitted.merge(files: file_blobs) : permitted
  end

  def validate_files
    return unless params.key?(:files)
    return if params[:files].is_a?(Array) && file_blobs.all?

    render_could_not_create_error(I18n.t('errors.attachments.invalid'))
  end

  # An id that matches no upload this account can use resolves to nil. One id past the limit is
  # enough for the model to reject the list.
  def file_blobs
    @file_blobs ||= params[:files].uniq.first(MailDraft::FILES_LIMIT + 1).map do |signed_id|
      AccountBlobFinder.new(Current.account).find_signed(signed_id)
    end
  end
end

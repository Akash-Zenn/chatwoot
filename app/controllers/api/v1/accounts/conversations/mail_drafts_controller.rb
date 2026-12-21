# Where the ZenSpace chat agent (with its agent bot token) files an email to the conversation's
# customer for the team to approve (MailDraft, MailDrafts::CreateService).
class Api::V1::Accounts::Conversations::MailDraftsController < Api::V1::Accounts::Conversations::BaseController
  def create
    @mail_draft, @already_queued = MailDrafts::CreateService.new(conversation: @conversation, params: draft_params).perform
    render :create, status: @already_queued ? :ok : :created
  end

  private

  def draft_params
    params.permit(
      :kind, :to_email, :subject, :message, :customer_name, :estimate_headline,
      :rendered_html, :rendered_text, :source_key, :pdf_base64, :pdf_filename
    ).to_h.symbolize_keys
  end
end

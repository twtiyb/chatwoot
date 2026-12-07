class Api::V1::Widget::CampaignsController < Api::V1::Widget::BaseController
  skip_before_action :set_contact, only: [:index]

  def index
    account = @web_widget.inbox.account
    @campaigns = if account.feature_enabled?('campaigns')
                   @web_widget
                     .inbox
                     .campaigns
                     .where(enabled: true, account_id: account.id)
                     .where("trigger_rules->'manual' IS DISTINCT FROM 'true'::jsonb")
                     .includes(:sender)
                 else
                   []
                 end
  end

  def trigger
    return head :forbidden unless @current_account.feature_enabled?('campaigns') && !@contact.blocked?
    return head :forbidden unless auth_token_params[:inbox_id] == @web_widget.inbox.id

    campaign = @web_widget.inbox.campaigns.find_by!(display_id: params[:id], enabled: true)
    return head :not_found unless campaign.manual_trigger? && campaign.active?
    return head :forbidden if campaign.trigger_only_during_business_hours? && @web_widget.inbox.out_of_office?

    @contact_inbox.with_lock do
      @conversation = conversation || create_manual_conversation(campaign)
      @conversation.update!(status: :open) if @conversation.resolved?
      @message = campaign_message(campaign)
    end
    @message.reload
  end

  private

  def create_manual_conversation(campaign)
    @contact_inbox.conversations.create!(account: @current_account, inbox: @web_widget.inbox,
                                         contact: @contact, campaign: campaign)
  end

  def campaign_message(campaign)
    existing = @conversation.messages.outgoing.find_by("additional_attributes->>'campaign_id' = ?", campaign.id.to_s)
    return existing if existing

    attributes = ActionController::Parameters.new(content: campaign.message, campaign_id: campaign.id)
    Messages::MessageBuilder.new(campaign.sender, @conversation, attributes).perform
  end
end

require 'rails_helper'

RSpec.describe '/api/v1/widget/campaigns', type: :request do
  let(:account) { create(:account) }
  let(:web_widget) { create(:channel_widget, account: account) }
  let!(:campaign_1) { create(:campaign, inbox: web_widget.inbox, enabled: true, account: account, trigger_rules: { url: 'https://test.com' }) }
  let!(:campaign_2) { create(:campaign, inbox: web_widget.inbox, enabled: false, account: account, trigger_rules: { url: 'https://test.com' }) }

  describe 'GET /api/v1/widget/campaigns' do
    let(:params) { { website_token: web_widget.website_token } }

    context 'when campaigns feature is enabled' do
      before do
        account.enable_features!('campaigns')
      end

      it 'returns the list of enabled campaigns' do
        get '/api/v1/widget/campaigns', params: params

        expect(response).to have_http_status(:success)
        json_response = response.parsed_body
        expect(json_response.length).to eq 1
        expect(json_response.pluck('id')).to include(campaign_1.display_id)
        expect(json_response.pluck('id')).not_to include(campaign_2.display_id)
      end
    end

    context 'when campaigns feature is disabled' do
      before do
        account.disable_features!('campaigns')
      end

      it 'returns empty array' do
        get '/api/v1/widget/campaigns', params: params

        expect(response).to have_http_status(:success)
        json_response = response.parsed_body
        expect(json_response).to eq []
      end
    end

    context 'with invalid website token' do
      it 'returns not found status' do
        get '/api/v1/widget/campaigns', params: { website_token: '' }
        expect(response).to have_http_status(:not_found)
      end
    end
  end

  describe 'POST /api/v1/widget/campaigns/:id/trigger' do
    let(:contact) { create(:contact, account: account) }
    let(:contact_inbox) { create(:contact_inbox, contact: contact, inbox: web_widget.inbox) }
    let(:token) { Widget::TokenService.new(payload: { source_id: contact_inbox.source_id, inbox_id: web_widget.inbox.id }).generate_token }
    let!(:manual_campaign) do
      create(:campaign, inbox: web_widget.inbox, account: account, enabled: true, trigger_rules: { manual: true })
    end

    before { account.enable_features!('campaigns') }

    def trigger_campaign(campaign = manual_campaign)
      post "/api/v1/widget/campaigns/#{campaign.display_id}/trigger",
           headers: { 'X-Auth-Token' => token }, params: { website_token: web_widget.website_token }, as: :json
    end

    it 'creates a conversation and a real outgoing message for a new visitor' do
      expect { trigger_campaign }.to change { contact_inbox.conversations.count }.by(1)
      expect(response).to have_http_status(:ok)
      conversation = contact_inbox.conversations.last
      expect(conversation.messages.outgoing.last.content).to eq(manual_campaign.message)
      expect(response.parsed_body['conversation_id']).to eq(conversation.display_id)
    end

    it 'reuses an existing conversation and avoids duplicate messages' do
      conversation = create(:conversation, account: account, inbox: web_widget.inbox, contact: contact, contact_inbox: contact_inbox)
      expect { trigger_campaign }.not_to(change { contact_inbox.conversations.count })
      expect(response).to have_http_status(:ok)
      expect { trigger_campaign }.not_to(change { conversation.messages.outgoing.count })
      expect(response).to have_http_status(:ok)
      expect(conversation.messages.outgoing.last.content).to eq(manual_campaign.message)
    end

    it 'keeps manual campaigns out of the automatic campaign list' do
      get '/api/v1/widget/campaigns', params: { website_token: web_widget.website_token }
      expect(response.parsed_body.pluck('id')).not_to include(manual_campaign.display_id)
    end

    it 'does not trigger an automatic campaign manually' do
      trigger_campaign(campaign_1)
      expect(response).to have_http_status(:not_found)
      expect(contact_inbox.conversations).to be_empty
    end

    it 'does not trigger a disabled campaign' do
      manual_campaign.update!(enabled: false)
      trigger_campaign
      expect(response).to have_http_status(:not_found)
      expect(contact_inbox.conversations).to be_empty
    end

    it 'does not trigger a campaign for blocked contacts' do
      contact.update!(blocked: true)
      trigger_campaign
      expect(response).to have_http_status(:forbidden)
      expect(contact_inbox.conversations).to be_empty
    end
  end
end

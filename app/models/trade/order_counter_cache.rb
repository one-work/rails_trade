module Trade
  class OrderCounterCache < ApplicationRecord
    include Statis::Ext::Config

    attribute :state, :json
    attribute :payment_status, :string
    if ['PostgreSQL', 'PostGIS'].include?(connection.adapter_name)
      attribute :agent_id, :uuid, index: true
    else
      attribute :agent_id, :integer, index: true
    end

    belongs_to :organ, class_name: 'Org::Organ', optional: true

    def sum_columns
      {
        amount: 'amount',
        unreceived: 'unreceived_amount',
        received: 'received_amount'
      }
    end

  end
end

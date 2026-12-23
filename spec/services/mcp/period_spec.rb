require 'rails_helper'

RSpec.describe Mcp::Period do
  let(:account) { create(:account) }

  it 'starts today at midnight in the account\'s reporting time zone' do
    account.update!(reporting_timezone: 'Asia/Kolkata')

    travel_to(Time.utc(2026, 12, 23, 20, 0)) do
      period = described_class.new(account: account, arguments: {}, default: 'today')

      expect(period.range.begin).to eq(Time.utc(2026, 12, 23, 18, 30))
      expect(period.to_h[:time_zone]).to eq('Asia/Kolkata')
    end
  end

  it 'covers the whole of yesterday' do
    travel_to(Time.utc(2026, 12, 23, 10, 0)) do
      range = described_class.new(account: account, arguments: { 'period' => 'yesterday' }, default: 'today').range

      expect(range.begin).to eq(Time.utc(2026, 12, 22))
      expect(range.end).to eq(Time.utc(2026, 12, 22).end_of_day)
    end
  end

  it 'refuses a time it cannot read' do
    expect { described_class.new(account: account, arguments: { 'from' => 'last tuesday' }, default: 'today') }
      .to raise_error(Mcp::Tools::BaseTool::InvalidArguments, 'from must be an ISO 8601 time')
  end
end

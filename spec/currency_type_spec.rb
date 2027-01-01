# frozen_string_literal: true
require 'spec_helper'
require 'open3'

RSpec.describe 'currency attribute type' do
  let(:model) do
    Class.new(ActiveRecord::Base) do
      self.table_name = 'money_records'
      attribute :price_currency, :currency
    end
  end

  it 'casts currency codes and persists currency instances as ISO codes' do
    record = model.create!(price_currency: 'usd')
    expect(record.price_currency).to eq(Money::Currency.new('USD'))
    expect(record.reload.price_currency).to eq(Money::Currency.new('USD'))
    expect(model.where(price_currency: 'usd').pluck(:id)).to include(record.id)
    record.update!(price_currency: Money::Currency.new('CAD'))
    expect(record.reload.price_currency.iso_code).to eq('CAD')
  end

  it 'registers when ActiveRecord loads after the gem' do
    script = "require 'rails'; require 'money'; require 'active_record'; ActiveRecord::Base.establish_connection(adapter: 'sqlite3', database: ':memory:'); abort unless ActiveRecord::Type.lookup(:currency).is_a?(MoneyColumn::CurrencyType)"
    output, status = Open3.capture2e('ruby', '-Ilib', '-e', script)
    expect(status.success?).to be(true), output
  end

  it 'preserves nil and rejects unknown currencies' do
    record = model.create!(price_currency: nil)
    expect(record.reload.price_currency).to be_nil
    expect { record.price_currency = 'invalid'; record.price_currency }.to raise_error(Money::Currency::UnknownCurrency)
  end
end

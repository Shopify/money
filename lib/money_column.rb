# frozen_string_literal: true

require_relative 'money_column/active_record_hooks'
require_relative 'money_column/active_record_type'
require_relative 'money_column/currency_type'

ActiveRecord::Type.register(:currency, MoneyColumn::CurrencyType)
require_relative 'money_column/railtie'

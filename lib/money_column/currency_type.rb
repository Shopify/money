# frozen_string_literal: true

module MoneyColumn
  class CurrencyType < ActiveRecord::Type::String
    def cast(value)
      return if value.nil?
      return value if value.is_a?(Money::Currency)
      Money::Currency.new(value)
    end

    def serialize(value)
      cast(value)&.iso_code
    end
  end
end

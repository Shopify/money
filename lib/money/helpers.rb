# frozen_string_literal: true

require 'bigdecimal'

class Money
  module Helpers
    extend self

    DECIMAL_ZERO = BigDecimal(0).freeze
    MAX_DECIMAL = 21
    # Maximum supported absolute value of BigDecimal#exponent.
    # This limit rejects compact values such as "1e1000000000" and
    # "1e-1000000000" before division, #subunits, or #to_s expands them.
    MAX_INTEGER_DIGITS = 1000

    def value_to_decimal(num)
      value =
        case num
        when Money
          num.value
        when BigDecimal
          num
        when nil, 0, ''
          DECIMAL_ZERO
        when Integer
          BigDecimal(num)
        when Float
          BigDecimal(num, Float::DIG)
        when Rational
          BigDecimal(num, MAX_DECIMAL)
        when String
          BigDecimal(num)
        else
          raise ArgumentError, "could not parse as decimal #{num.inspect}"
        end
      return DECIMAL_ZERO if value.sign == BigDecimal::SIGN_NEGATIVE_ZERO
      # Check at parse time, before callers such as Converter#from_subunits do
      # arithmetic on the value: BigDecimal division with a huge exponent can
      # hang the process before Money#initialize gets to reject the result.
      check_magnitude!(value)
      value
    end

    def check_magnitude!(value)
      return if value.exponent.abs <= MAX_INTEGER_DIGITS

      raise ArgumentError, "value exponent exceeds the supported range of +/-#{MAX_INTEGER_DIGITS}"
    end

    def value_to_currency(currency)
      case currency
      when Money::Currency, Money::NullCurrency
        currency
      when nil, ''
        default = Money::Config.current.currency
        raise(Money::Currency::UnknownCurrency, 'missing currency') if default.nil? || default == ''
        value_to_currency(default)
      when 'xxx', 'XXX'
        Money::NULL_CURRENCY
      when String
        Currency.find!(currency)
      else
        raise ArgumentError, "could not parse as currency #{currency.inspect}"
      end
    end
  end
end

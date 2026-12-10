# frozen_string_literal: true
require 'spec_helper'

RSpec.describe "Allocator" do
  describe "allocate"do
    specify "#allocate takes no action when one gets all" do
      expect(new_allocator(5).allocate([1])).to eq([Money.new(5)])
    end

    specify "#allocate does not lose pennies" do
      monies = new_allocator(0.05).allocate([0.3,0.7])
      expect(monies[0]).to eq(Money.new(0.02))
      expect(monies[1]).to eq(Money.new(0.03))
    end

    specify "#allocate does not lose dollars with non-decimal currency" do
      monies = new_allocator(5, 'JPY').allocate([0.3,0.7])
      expect(monies[0]).to eq(Money.new(2, 'JPY'))
      expect(monies[1]).to eq(Money.new(3, 'JPY'))
    end

    specify "#allocate does not lose dollars with three decimal currency" do
      monies = new_allocator(0.005, 'JOD').allocate([0.3,0.7])
      expect(monies[0]).to eq(Money.new(0.002, 'JOD'))
      expect(monies[1]).to eq(Money.new(0.003, 'JOD'))
    end

    specify "#allocate does not lose pennies even when given a lossy split" do
      monies = new_allocator(1).allocate([0.333,0.333, 0.333])
      expect(monies[0].subunits).to eq(34)
      expect(monies[1].subunits).to eq(33)
      expect(monies[2].subunits).to eq(33)
    end

    specify "#allocate requires total to be less than 1" do
      expect { new_allocator(0.05).allocate([0.5,0.6]) }.to raise_error(ArgumentError)
    end

    specify "#allocate requires at least one split" do
      expect { new_allocator(0.05).allocate([]) }.to raise_error(ArgumentError)
    end

    specify "#allocate will use rationals if provided" do
      splits = [128400,20439,14589,14589,25936].map{ |num| Rational(num, 203953) } # sums to > 1 if converted to float
      expect(new_allocator(2.25).allocate(splits, :roundrobin)).to eq([Money.new(1.42), Money.new(0.23), Money.new(0.16), Money.new(0.16), Money.new(0.28)])
    end

    specify "#allocate will convert rationals with high precision" do
      ratios = [Rational(1, 1), Rational(0)]
      expect(new_allocator("858993456.12").allocate(ratios)).to eq([Money.new("858993456.12"), Money.new(0, Money::NULL_CURRENCY)])
      ratios = [Rational(1, 6), Rational(5, 6)]
      expect(new_allocator("3.00").allocate(ratios)).to eq([Money.new("0.50"), Money.new("2.50")])
    end

    specify "#allocate doesn't raise with weird negative rational ratios" do
      rate = Rational(-5, 1201)
      expect { new_allocator(1).allocate([rate, 1 - rate]) }.not_to raise_error
    end

    specify "#allocate handles BigDecimal splits" do
      splits = [BigDecimal("0.25"), BigDecimal("0.75")]
      expect(new_allocator(10).allocate(splits)).to eq([Money.new(2.50), Money.new(7.50)])
    end

    specify "#allocate handles Float splits" do
      splits = [0.25, 0.75]
      expect(new_allocator(10).allocate(splits)).to eq([Money.new(2.50), Money.new(7.50)])
    end

    specify "#allocate handles Rational splits" do
      splits = [Rational(1, 4), Rational(3, 4)]
      expect(new_allocator(10).allocate(splits)).to eq([Money.new(2.50), Money.new(7.50)])
    end


    specify "#allocate raise ArgumentError when invalid strategy is provided" do
      expect { new_allocator(0.03).allocate([0.5, 0.5], :bad_strategy_name) }.to raise_error(ArgumentError, "Invalid strategy. Valid options: :roundrobin, :roundrobin_reverse, :nearest")
    end

    specify "#allocate defaults to :nearest strategy" do
      # With :nearest, the party closest to the next whole subunit gets the leftover.
      monies = new_allocator(1).allocate([0.02, 0.98])
      expect(monies[0]).to eq(Money.new(0.02))
      expect(monies[1]).to eq(Money.new(0.98))
    end

    specify "#allocate uses the configured default_allocation_strategy" do
      Money.with_config(default_allocation_strategy: :roundrobin) do
        # With :roundrobin, leftover subunits accumulate from the first allocation.
        monies = new_allocator(0.05).allocate([0.33, 0.34, 0.33])
        expect(monies[0]).to eq(Money.new(0.02))
        expect(monies[1]).to eq(Money.new(0.02))
        expect(monies[2]).to eq(Money.new(0.01))
      end
    end

    specify "#allocate exact splits produce no leftover regardless of strategy" do
      monies = new_allocator(1).allocate([0.02, 0.98], :roundrobin)
      expect(monies[0]).to eq(Money.new(0.02))
      expect(monies[1]).to eq(Money.new(0.98))
    end

    specify "#allocate raises an error when splits exceed 100%" do
      expect { new_allocator(0.03).allocate([0.5, 0.6]) }.to raise_error(ArgumentError, "allocations add to more than 100%")
    end

    specify "#allocate scales up allocations less than 100%, preserving the relative magnitude of each chunk" do
      # Allocations sum to 0.3
      # This is analogous to new_allocator(12).allocate([1/3, 2/3])
      monies = new_allocator(12).allocate([0.1, 0.2])
      expect(monies[0]).to eq(Money.new(4))
      expect(monies[1]).to eq(Money.new(8))

      # Allocations sum to .661
      monies = new_allocator(488.51).allocate([0.111, 0.05, 0.5])
      expect(monies[0]).to eq(Money.new(82.04)) # <-- leftover penny
      expect(monies[1]).to eq(Money.new(36.95))
      expect(monies[2]).to eq(Money.new(369.52))

      monies = new_allocator(488.51).allocate([0.111, 0.05, 0.5], :roundrobin_reverse)
      expect(monies[0]).to eq(Money.new(82.03))
      expect(monies[1]).to eq(Money.new(36.95))
      expect(monies[2]).to eq(Money.new(369.53)) # <-- leftover penny

      monies = new_allocator(488.51).allocate([0.05, 0.111, 0.5], :nearest)
      expect(monies[0]).to eq(Money.new(36.95))
      expect(monies[1]).to eq(Money.new(82.04)) # <-- leftover penny
      expect(monies[2]).to eq(Money.new(369.52))
    end

    specify "#allocate fills pennies from beginning to end with roundrobin strategy" do
      #round robin for 1 penny
      monies = new_allocator(0.03).allocate([0.5, 0.5], :roundrobin)
      expect(monies[0]).to eq(Money.new(0.02)) # <-- gets 1 penny
      expect(monies[1]).to eq(Money.new(0.01)) # <-- gets no penny

      #round robin for 2 pennies
      monies = new_allocator(10.55).allocate([0.25, 0.5, 0.25], :roundrobin)
      expect(monies[0]).to eq(Money.new(2.64)) # <-- gets 1 penny
      expect(monies[1]).to eq(Money.new(5.28)) # <-- gets 1 penny
      expect(monies[2]).to eq(Money.new(2.63)) # <-- gets no penny

      #round robin for 3 pennies
      monies = new_allocator(195.35).allocate([0.025, 0.025, 0.125, 0.125, 0.4, 0.3], :roundrobin)
      expect(monies[0]).to eq(Money.new(4.89)) # <-- gets 1 penny
      expect(monies[1]).to eq(Money.new(4.89)) # <-- gets 1 penny
      expect(monies[2]).to eq(Money.new(24.42)) # <-- gets 1 penny
      expect(monies[3]).to eq(Money.new(24.41)) # <-- gets no penny
      expect(monies[4]).to eq(Money.new(78.14)) # <-- gets no penny
      expect(monies[5]).to eq(Money.new(58.60)) # <-- gets no penny

      #round robin for 0 pennies
      monies = new_allocator(101).allocate([0.25, 0.25, 0.25, 0.25], :roundrobin)
      expect(monies[0]).to eq(Money.new(25.25)) # <-- gets no penny
      expect(monies[1]).to eq(Money.new(25.25)) # <-- gets no penny
      expect(monies[2]).to eq(Money.new(25.25)) # <-- gets no penny
      expect(monies[3]).to eq(Money.new(25.25)) # <-- gets no penny
    end

    specify "#allocate fills pennies from end to beginning with roundrobin_reverse strategy" do
      #round robin reverse for 1 penny
      monies = new_allocator(0.05).allocate([0.3,0.7], :roundrobin_reverse)
      expect(monies[0]).to eq(Money.new(0.01)) # <-- gets no penny
      expect(monies[1]).to eq(Money.new(0.04)) # <-- gets 1 penny

      #round robin reverse for 2 pennies
      monies = new_allocator(10.55).allocate([0.25, 0.5, 0.25], :roundrobin_reverse)
      expect(monies[0]).to eq(Money.new(2.63)) # <-- gets no penny
      expect(monies[1]).to eq(Money.new(5.28)) # <-- gets 1 penny
      expect(monies[2]).to eq(Money.new(2.64)) # <-- gets 1 penny

      #round robin reverse for 3 pennies
      monies = new_allocator(195.35).allocate([0.025, 0.025, 0.125, 0.125, 0.4, 0.3], :roundrobin_reverse)
      expect(monies[0]).to eq(Money.new(4.88)) #  <-- gets no penny
      expect(monies[1]).to eq(Money.new(4.88)) #  <-- gets no penny
      expect(monies[2]).to eq(Money.new(24.41)) # <-- gets no penny
      expect(monies[3]).to eq(Money.new(24.42)) # <-- gets 1 penny
      expect(monies[4]).to eq(Money.new(78.15)) # <-- gets 1 penny
      expect(monies[5]).to eq(Money.new(58.61)) # <-- gets 1 penny

      #round robin reverse for 0 pennies
      monies = new_allocator(101).allocate([0.25, 0.25, 0.25, 0.25], :roundrobin_reverse)
      expect(monies[0]).to eq(Money.new(25.25)) # <-- gets no penny
      expect(monies[1]).to eq(Money.new(25.25)) # <-- gets no penny
      expect(monies[2]).to eq(Money.new(25.25)) # <-- gets no penny
      expect(monies[3]).to eq(Money.new(25.25)) # <-- gets no penny
    end

    specify "#allocate :nearest strategy distributes pennies first to the number which is nearest to the next whole cent" do
      #nearest for 1 penny
      monies = new_allocator(0.03).allocate([0.5, 0.5], :nearest)
      expect(monies[0]).to eq(Money.new(0.02)) # <-- gets 1 penny
      expect(monies[1]).to eq(Money.new(0.01)) # <-- gets no penny

      #Nearest for 2 pennies
      monies = new_allocator(10.55).allocate([0.25, 0.5, 0.25], :nearest)
      expect(monies[0]).to eq(Money.new(2.64)) # <-- gets 1 penny
      expect(monies[1]).to eq(Money.new(5.27)) # <-- gets no penny
      expect(monies[2]).to eq(Money.new(2.64)) # <-- gets 1 penny

      #Nearest for 3 pennies
      monies = new_allocator(195.35).allocate([0.025, 0.025, 0.125, 0.125, 0.4, 0.3], :nearest)
      expect(monies[0]).to eq(Money.new(4.88)) #  <-- gets no penny
      expect(monies[1]).to eq(Money.new(4.88)) #  <-- gets no penny
      expect(monies[2]).to eq(Money.new(24.42)) # <-- gets 1 penny
      expect(monies[3]).to eq(Money.new(24.42)) # <-- gets 1 penny
      expect(monies[4]).to eq(Money.new(78.14)) # <-- gets no penny
      expect(monies[5]).to eq(Money.new(58.61)) # <-- gets 1 penny

      #Nearest for 0 pennies
      monies = new_allocator(101).allocate([0.25, 0.25, 0.25, 0.25], :nearest)
      expect(monies[0]).to eq(Money.new(25.25)) # <-- gets no penny
      expect(monies[1]).to eq(Money.new(25.25)) # <-- gets no penny
      expect(monies[2]).to eq(Money.new(25.25)) # <-- gets no penny
      expect(monies[3]).to eq(Money.new(25.25)) # <-- gets no penny
    end

    specify "#allocate :roundrobin strategy distributes leftovers from left to right when the currency does not use two decimal places (e.g. `JPY`)" do
      #Roundrobin for 1 yen
      monies = new_allocator(31, 'JPY').allocate([0.5,0.5], :roundrobin)
      expect(monies[0]).to eq(Money.new(16, 'JPY'))
      expect(monies[1]).to eq(Money.new(15, 'JPY'))

      #Roundrobin for 3 yen
      monies = new_allocator(19535, "JPY").allocate([0.025, 0.025, 0.125, 0.125, 0.4, 0.3], :roundrobin)
      expect(monies[0]).to eq(Money.new(489, "JPY")) #  <-- gets 1 yen
      expect(monies[1]).to eq(Money.new(489, "JPY")) #  <-- gets 1 yen
      expect(monies[2]).to eq(Money.new(2442, "JPY")) # <-- gets 1 yen
      expect(monies[3]).to eq(Money.new(2441, "JPY")) # <-- gets no yen
      expect(monies[4]).to eq(Money.new(7814, "JPY")) # <-- gets no yen
      expect(monies[5]).to eq(Money.new(5860, "JPY")) # <-- gets no yen
    end

    specify "#allocate :roundrobin_reverse strategy distributes leftovers from right to left when the currency does not use two decimal places (e.g. `JPY`)" do
      #Roundrobin for 1 yen
      monies = new_allocator(31, 'JPY').allocate([0.5,0.5], :roundrobin_reverse)
      expect(monies[0]).to eq(Money.new(15, 'JPY'))
      expect(monies[1]).to eq(Money.new(16, 'JPY'))

      #Roundrobin for 3 yen
      monies = new_allocator(19535, "JPY").allocate([0.025, 0.025, 0.125, 0.125, 0.4, 0.3], :roundrobin_reverse)
      expect(monies[0]).to eq(Money.new(488, "JPY")) #  <-- gets no yen
      expect(monies[1]).to eq(Money.new(488, "JPY")) #  <-- gets no yen
      expect(monies[2]).to eq(Money.new(2441, "JPY")) # <-- gets no yen
      expect(monies[3]).to eq(Money.new(2442, "JPY")) # <-- gets 1 yen
      expect(monies[4]).to eq(Money.new(7815, "JPY")) # <-- gets 1 yen
      expect(monies[5]).to eq(Money.new(5861, "JPY")) # <-- gets 1 yen
    end

    specify "#allocate :nearest strategy distributes leftovers to the nearest whole subunity when the currency does not use two decimal places (e.g. `JPY`)" do
      #Nearest for 1 yen
      monies = new_allocator(31, 'JPY').allocate([0.5,0.5], :nearest)
      expect(monies[0]).to eq(Money.new(16, 'JPY'))
      expect(monies[1]).to eq(Money.new(15, 'JPY'))

      #Nearest for 3 yen
      monies = new_allocator(19535, "JPY").allocate([0.025, 0.025, 0.125, 0.125, 0.4, 0.3], :nearest)
      expect(monies[0]).to eq(Money.new(488, "JPY")) #  <-- gets no yen
      expect(monies[1]).to eq(Money.new(488, "JPY")) #  <-- gets no yen
      expect(monies[2]).to eq(Money.new(2442, "JPY")) # <-- gets 1 yen
      expect(monies[3]).to eq(Money.new(2442, "JPY")) # <-- gets 1 yen
      expect(monies[4]).to eq(Money.new(7814, "JPY")) # <-- gets no yen
      expect(monies[5]).to eq(Money.new(5861, "JPY")) # <-- gets 1 yen
    end

    describe "weight bounds" do
      let(:max_digits) { Money::Allocator::MAX_WEIGHT_DIGITS }

      it "raises on BigDecimal weights with out-of-range exponents" do
        expect { new_allocator(10).allocate([BigDecimal("1e1000000000")]) }.to raise_error(ArgumentError, /supported range/)
        expect { new_allocator(10).allocate([BigDecimal("1e-1000000000")]) }.to raise_error(ArgumentError, /supported range/)
      end

      it "raises on BigDecimal weights exceeding supported precision" do
        too_many_digits = BigDecimal("0." + ("1" * (max_digits + 1)))
        expect { new_allocator(10).allocate([too_many_digits]) }.to raise_error(ArgumentError, /supported precision/)

        too_many_fractional_digits = BigDecimal("1e-#{max_digits + 1}")
        expect { new_allocator(10).allocate([too_many_fractional_digits]) }.to raise_error(ArgumentError, /supported precision/)
      end

      it "raises on non-finite Float and BigDecimal weights" do
        expect { new_allocator(10).allocate([Float::NAN]) }.to raise_error(ArgumentError, /must be finite/)
        expect { new_allocator(10).allocate([Float::INFINITY]) }.to raise_error(ArgumentError, /must be finite/)
        expect { new_allocator(10).allocate([-Float::INFINITY]) }.to raise_error(ArgumentError, /must be finite/)
        expect { new_allocator(10).allocate([BigDecimal("NaN")]) }.to raise_error(ArgumentError, /must be finite/)
        expect { new_allocator(10).allocate([BigDecimal("Infinity")]) }.to raise_error(ArgumentError, /must be finite/)
        expect { new_allocator(10).allocate([BigDecimal("-Infinity")]) }.to raise_error(ArgumentError, /must be finite/)
      end

      it "raises on String weights with out-of-range exponents, excessive precision, or invalid format" do
        expect { new_allocator(10).allocate(["1e1000000000"]) }.to raise_error(ArgumentError, /supported range/)
        expect { new_allocator(10).allocate(["1e-1000000000"]) }.to raise_error(ArgumentError, /supported range/)
        expect { new_allocator(10).allocate(["0." + ("1" * (max_digits + 1))]) }.to raise_error(ArgumentError, /supported precision/)
        expect { new_allocator(10).allocate(["invalid"]) }.to raise_error(ArgumentError)
      end

      it "accepts valid String decimal weights" do
        expect(new_allocator(10).allocate(["0.25", "0.75"])).to eq([Money.new(2.50), Money.new(7.50)])
      end

      it "raises on Rational weights whose numerator or denominator exceeds the bound" do
        over = 10**(max_digits + 1)
        expect { new_allocator(10).allocate([Rational(1, over)]) }.to raise_error(ArgumentError, /supported range/)
        expect { new_allocator(10).allocate([Rational(over, 1)]) }.to raise_error(ArgumentError, /supported range/)
        expect { new_allocator(10).allocate([Rational(-over, 1)]) }.to raise_error(ArgumentError, /supported range/)
      end

      it "raises on Integer weights exceeding the bound" do
        over = 10**(max_digits + 1)
        expect { new_allocator(10).allocate([over]) }.to raise_error(ArgumentError, /supported range/)
        expect { new_allocator(10).allocate([-over]) }.to raise_error(ArgumentError, /supported range/)
      end

      it "raises on unsupported weight types" do
        expect { new_allocator(10).allocate([nil]) }.to raise_error(ArgumentError, /could not parse as allocation weight/)
        expect { new_allocator(10).allocate([Object.new]) }.to raise_error(ArgumentError, /could not parse as allocation weight/)
      end

      it "accepts weights at the supported boundary" do
        tiny = BigDecimal("1e-#{max_digits}")
        expect(new_allocator(10).allocate([tiny, BigDecimal("1") - tiny], :nearest)).to eq([Money.new(0), Money.new(10)])

        limit = 10**max_digits
        expect(new_allocator(10).allocate([Rational(1, limit), Rational(limit - 1, limit)], :nearest)).to eq([Money.new(0), Money.new(10)])
      end

      it "does not mutate the caller splits array" do
        splits = [0.25, 0.75]
        new_allocator(10).allocate(splits)
        expect(splits).to eq([0.25, 0.75])
      end
    end
  end

  describe 'allocate_max_amounts' do
    specify "#allocate_max_amounts returns the weighted allocation without exceeding the maxima when there is room for the remainder" do
      expect(
        new_allocator(30.75).allocate_max_amounts([Money.new(26), Money.new(4.75)]),
      ).to eq([Money.new(26), Money.new(4.75)])
    end

    specify "#allocate_max_amounts returns the weighted allocation without exceeding the maxima when there is room for the remainder with currency" do
      expect(
        new_allocator(3075, 'JPY').allocate_max_amounts([Money.new(2600, 'JPY'), Money.new(475, 'JPY')]),
      ).to eq([Money.new(2600, 'JPY'), Money.new(475, 'JPY')])
    end

    specify "#allocate_max_amounts legal computation with no currency objects" do
      expect(
        new_allocator(3075, 'JPY').allocate_max_amounts([2600, 475]),
      ).to eq([Money.new(2600, 'JPY'), Money.new(475, 'JPY')])

      expect(
        new_allocator(3075, Money::NULL_CURRENCY).allocate_max_amounts([Money.new(2600, 'JPY'), Money.new(475, 'JPY')]),
      ).to eq([Money.new(2600, 'JPY'), Money.new(475, 'JPY')])
    end

    specify "#allocate_max_amounts illegal computation across currencies" do
      expect {
        new_allocator(3075, 'USD').allocate_max_amounts([Money.new(2600, 'JPY'), Money.new(475, 'JPY')])
      }.to raise_error(ArgumentError)
    end

    specify "#allocate_max_amounts drops the remainder when returning the weighted allocation without exceeding the maxima when there is no room for the remainder" do
      expect(
        new_allocator(30.75).allocate_max_amounts([Money.new(26), Money.new(4.74)]),
      ).to eq([Money.new(26), Money.new(4.74)])
    end

    specify "#allocate_max_amounts returns the weighted allocation when there is no remainder" do
      expect(
        new_allocator(30).allocate_max_amounts([Money.new(15), Money.new(15)]),
      ).to eq([Money.new(15), Money.new(15)])
    end

    specify "#allocate_max_amounts allocates the remainder round-robin when the maxima are not reached" do
      expect(
        new_allocator(1).allocate_max_amounts([Money.new(33), Money.new(33), Money.new(33)]),
      ).to eq([Money.new(0.34), Money.new(0.33), Money.new(0.33)])
    end

    specify "#allocate_max_amounts allocates up to the maxima specified" do
      expect(
        new_allocator(100).allocate_max_amounts([Money.new(5), Money.new(2)]),
      ).to eq([Money.new(5), Money.new(2)])
    end

    specify "#allocate_max_amounts supports all-zero maxima" do
      expect(
        new_allocator(3).allocate_max_amounts([Money.new(0, Money::NULL_CURRENCY), Money.new(0, Money::NULL_CURRENCY), Money.new(0, Money::NULL_CURRENCY)]),
      ).to eq([Money.new(0, Money::NULL_CURRENCY), Money.new(0, Money::NULL_CURRENCY), Money.new(0, Money::NULL_CURRENCY)])
    end

    specify "#allocate_max_amounts allocates the right amount without rounding error" do
      expect(
        new_allocator(24.2).allocate_max_amounts([Money.new(46), Money.new(46), Money.new(50), Money.new(50),Money.new(50)]),
        ).to eq([Money.new(4.6), Money.new(4.6), Money.new(5), Money.new(5), Money.new(5)])
    end
  end

  def new_allocator(amount, currency = nil)
    Money::Allocator.new(Money.new(amount, currency))
  end
end

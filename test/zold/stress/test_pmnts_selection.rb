# frozen_string_literal: true

# Copyright (c) 2018-2026 Yegor Bugayenko
#
# Permission is hereby granted, free of charge, to any person obtaining a copy
# of this software and associated documentation files (the 'Software'), to deal
# in the Software without restriction, including without limitation the rights
# to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
# copies of the Software, and to permit persons to whom the Software is
# furnished to do so, subject to the following conditions:
#
# The above copyright notice and this permission notice shall be included in all
# copies or substantial portions of the Software.
#
# THE SOFTWARE IS PROVIDED 'AS IS', WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
# IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
# FITNESS FOR A PARTICULAR PURPOSE AND NONINFINGEMENT. IN NO EVENT SHALL THE
# AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
# LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
# OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
# SOFTWARE.

require 'minitest/autorun'
require 'tempfile'
require 'timeout'
require 'zold/amount'
require_relative '../../../lib/zold/stress/pmnts'

class PmntsSelectionTest < Minitest::Test
  # In-memory balances: no wallet files, payment commands, or remote services.
  class Balances
    Wallet = Struct.new(:balance)

    def initialize(balances)
      @balances = balances
    end

    def all
      @balances.keys
    end

    def acq(id)
      yield Wallet.new(@balances.fetch(id))
    end

    def move(source, target, amount)
      @balances[source] -= amount
      @balances[target] += amount
    end
  end

  # Only simulate the balance effect of a successful payment.
  class LocalPayments < Zold::Stress::Pmnts
    attr_reader :sent

    def initialize(wallets, batch)
      super(pvt: 'fixture-only', wallets: wallets, remotes: nil, stats: nil, opts: { 'batch' => batch })
      @sent = []
    end

    private

    def pay_one(source, target, amount, _pvt)
      @wallets.move(source, target, amount)
      entry = { source: source, target: target, amount: amount }
      @sent << entry
      entry
    end
  end

  def test_rejects_a_pool_below_the_minimum
    minimum = Zold::Amount.new(zld: 0.0001)
    payments = LocalPayments.new(Balances.new(first: minimum, second: minimum), 1)
    error = assert_raises(RuntimeError) { Timeout.timeout(1) { payments.send } }
    assert_equal('No wallet can fund the minimum payment', error.message)
    assert_empty(payments.sent)
  end

  def test_chooses_an_eligible_source
    minimum = Zold::Amount.new(zld: 0.0001)
    payments = LocalPayments.new(Balances.new(first: minimum * 2, second: Zold::Amount::ZERO), 1)
    assert_equal(
      [{ source: :first, target: :second, amount: minimum }],
      Timeout.timeout(1) { payments.send }
    )
  end

  def test_rechecks_balances_after_each_payment
    minimum = Zold::Amount.new(zld: 0.0001)
    payments = LocalPayments.new(Balances.new(first: minimum * 2, second: Zold::Amount::ZERO), 2)
    error = assert_raises(RuntimeError) { Timeout.timeout(1) { payments.send } }
    assert_equal('No wallet can fund the minimum payment', error.message)
    assert_equal([{ source: :first, target: :second, amount: minimum }], payments.sent)
  end
end

# frozen_string_literal: true

require_relative "test_helper"

class ScoreCardTest < Minitest::Test
  include Builders

  def setup
    @card = Nobetci::ScoreCard.new
    @real = scenario
    @noise = scenario(truth: "sustur")
  end

  def test_missing_an_incident_costs_more_than_a_needless_call
    assert_equal 5, @card.add(@real, "sustur").penalty
    assert_equal 2, @card.add(@noise, "cagri").penalty
    assert_equal 1, @card.add(@noise, "bilet").penalty
    assert_equal 0, @card.add(@noise, "sustur").penalty
    assert_equal 8, @card.penalty
  end

  def test_none_wakes_the_human
    assert_predicate @card.add(@noise, "hicbiri"), :needless?
    refute_predicate @card.add(@real, "hicbiri"), :missed?
  end

  def test_badges
    assert_empty @card.badges
    @card.add(@real, "cagri")
    assert_equal 3, @card.badges.size
    @card.add(@real, "bilet")
    assert_equal ["Uyku Koruyucu (boşuna uyandırma yok)"], @card.badges
  end
end

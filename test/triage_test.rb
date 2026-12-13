# frozen_string_literal: true

require_relative "test_helper"

class TriageTest < Minitest::Test
  include Builders

  def verdict(answer) = triage { answer }.ask("alarm")

  def test_confident_answer_is_applied
    result = verdict({ "sustur" => 0.8, "cagri" => 0.2 })

    assert_equal "sustur", result.action
    assert_predicate result, :answered?
  end

  def test_none_goes_to_human
    result = verdict({ "hicbiri" => 0.9, "sustur" => 0.1 })

    assert_equal :none, result.reason
    assert_predicate result, :page?
    refute_predicate result, :answered?
  end

  def test_low_probability_and_refusal_go_to_human
    unsure = verdict({ "sustur" => 0.4, "bilet" => 0.35, "cagri" => 0.25 })
    refused = verdict({})

    assert_equal [:unsure, true], [unsure.reason, unsure.page?]
    assert_equal [:refused, true], [refused.reason, refused.page?]
  end

  def test_api_error_goes_to_human
    subject = triage { raise Nobetci::DecisionClient::Error, "kapalı" }
    result = subject.ask("alarm")

    assert_predicate result, :page?
    assert_predicate result, :error?
    assert_equal "kapalı", subject.last_error
  end

  def test_state_does_not_leak_the_truth
    Nobetci::Scenario.load_all.each do |item|
      state = Nobetci::Triage.describe(item.alarms)

      refute_includes state, item.id unless item.id == item.check
      refute_match(/cagri|bilet|sustur/, state)
    end
  end
end

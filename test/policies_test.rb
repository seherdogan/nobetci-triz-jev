# frozen_string_literal: true

require_relative "test_helper"

class PoliciesTest < Minitest::Test
  include Builders
  P = Nobetci::Policies

  def outcomes(policy, *scenarios) = shift(*scenarios).alarms.map { |alarm| policy.handle(alarm).outcome }

  def test_every_alarm_pages_each_repeat
    assert_equal %i[page page], outcomes(P::EveryAlarm.new, scenario(steps: [[0, "info"], [5, "info"]]))
  end

  def test_critical_only_mutes_the_rest
    assert_equal %i[mute page], outcomes(P::CriticalOnly.new, scenario(steps: [[0, "warning"], [5, "critical"]]))
  end

  def test_merge_pages_once_until_window_expires
    steps = [[0, "info"], [30, "info"], [61, "info"]]

    assert_equal %i[page merged page], outcomes(P::MergeOnly.new, scenario(steps:))
  end

  def test_different_services_are_not_merged
    assert_equal %i[page page], outcomes(P::MergeOnly.new, scenario(id: "a"), scenario(id: "b"))
  end

  def test_jev_gate_asks_again_when_a_muted_alarm_grows
    client = FakeClient.new { |state| state.include?("mesaj 9") ? { "cagri" => 0.9 } : { "sustur" => 0.9 } }
    gate = P::JevGate.new(triage: Nobetci::Triage.new(client:))
    steps = [[0, "warning"], [9, "warning"], [12, "critical"]]

    assert_equal %i[mute page merged], outcomes(gate, scenario(steps:))
    assert_equal 2, client.states.size
    assert_includes client.states.last, "mesaj 0"
  end

  def test_jev_gate_maps_ticket_and_none
    ticket = P::JevGate.new(triage: triage { { "bilet" => 0.9 } })
    none = P::JevGate.new(triage: triage { { "hicbiri" => 0.9 } })

    assert_equal %i[ticket], outcomes(ticket, scenario)
    assert_equal %i[page], outcomes(none, scenario)
  end
end

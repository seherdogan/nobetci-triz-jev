# frozen_string_literal: true

require "minitest/autorun"
require "stringio"
require "tmpdir"
require "fileutils"
require_relative "../lib/nobetci"

# Ağa çıkan her şeyin yerine geçen sahte nesneler.
class FakeTransport
  attr_reader :requests

  def initialize(status: 200, body: "{}", error: nil)
    @status = status
    @body = body
    @error = error
    @requests = []
  end

  def post(uri, headers, body)
    @requests << { uri:, headers:, body: }
    raise @error if @error

    [@status, @body]
  end
end

# Blok alarm metnini alır, { "cagri" => 0.9 } gibi olasılıklar döndürür. Boş hash = ret.
class FakeClient
  attr_reader :states

  def initialize(latency: 120.0, &answer)
    @latency = latency
    @answer = answer
    @states = []
  end

  def model = "sahte"

  def decide(state:, question:)
    @states << state
    raw = @answer.call(state)
    probabilities = raw.to_h { |key, probability| [question.option(key), probability] }
    Nobetci::Decision.new(probabilities:, latency_ms: @latency, refused: raw.empty?)
  end
end

module Builders
  def scenario(id: "olay", truth: "cagri", steps: [[0, "warning"]])
    Nobetci::Scenario.new(
      id:, service: "servis-#{id}", check: "kontrol", truth:, start_range: (0..0),
      steps: steps.map { |offset, severity| Nobetci::Step.new(offset:, severity:, message: "mesaj #{offset}", context: "bağlam") }
    )
  end

  def shift(*scenarios)
    Nobetci::Shift.new(seed: 0, alarms: scenarios.flat_map(&:alarms).sort_by(&:minute))
  end

  def triage(&answer) = Nobetci::Triage.new(client: FakeClient.new(&answer))
end

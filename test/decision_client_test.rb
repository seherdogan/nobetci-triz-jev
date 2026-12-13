# frozen_string_literal: true

require_relative "test_helper"

class DecisionClientTest < Minitest::Test
  def setup
    @question = Nobetci::Question.load
  end

  def client(transport)
    ticks = [100.0, 340.0]
    Nobetci::DecisionClient.new(api_key: "test", transport:, clock: -> { ticks.shift })
  end

  def body(answer) = JSON.generate(answers: { @question.id => answer })

  def test_parses_probabilities_and_latency
    transport = FakeTransport.new(body: body(type: "choice", probabilities: { cagri: 0.7, bilet: 0.2, hicbiri: 0.1 }))
    decision = client(transport).decide(state: "Disk %95", question: @question)

    assert_equal "cagri", decision.top.key
    assert_in_delta 0.7, decision.top_probability
    assert_in_delta 240.0, decision.latency_ms
    refute_predicate decision, :refused?
  end

  def test_request_contains_state_and_none_option
    transport = FakeTransport.new(body: body(probabilities: { cagri: 1.0 }))
    client(transport).decide(state: "Disk %95", question: @question)
    sent = JSON.parse(transport.requests.first.fetch(:body))

    assert_equal "Disk %95", sent.fetch("state")
    assert_equal %w[cagri bilet sustur hicbiri], sent.dig("questions", @question.id, "criteria").keys
    assert_equal "Bearer test", transport.requests.first.dig(:headers, "Authorization")
  end

  def test_unknown_labels_are_ignored
    transport = FakeTransport.new(body: body(probabilities: { uydurma: 0.9, sustur: 0.1 }))
    decision = client(transport).decide(state: "x", question: @question)

    assert_equal ["sustur"], decision.ranked.map { |option, _| option.key }
  end

  def test_refusal_and_missing_probabilities_never_invent_an_answer
    [{ type: "refusal" }, { type: "choice", choice: "sustur" }, nil].each do |answer|
      decision = client(FakeTransport.new(body: body(answer))).decide(state: "x", question: @question)

      assert_predicate decision, :refused?
      assert_nil decision.top
    end
  end

  def test_http_error_invalid_json_and_timeout_raise
    transports = [FakeTransport.new(status: 401, body: '{"error":{"message":"No auth"}}'),
                  FakeTransport.new(status: 500, body: '{"error":"bozuk"}'),
                  FakeTransport.new(body: "<html>"), FakeTransport.new(body: "[]"),
                  FakeTransport.new(error: Net::ReadTimeout.new)]
    transports.each do |transport|
      assert_raises(Nobetci::DecisionClient::Error) { client(transport).decide(state: "x", question: @question) }
    end
  end

  def test_api_key_is_required
    assert_raises(KeyError) { Nobetci::DecisionClient.from_env({}) }
    assert_raises(ArgumentError) { Nobetci::DecisionClient.from_env({ "OPENROUTER_API_KEY" => " " }) }
  end
end

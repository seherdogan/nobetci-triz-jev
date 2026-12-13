# frozen_string_literal: true

module Nobetci
  # Jev kararının uygulamadaki karşılığı. action: "cagri" | "bilet" | "sustur"
  Verdict = Data.define(:action, :reason, :decision) do
    def page? = action == "cagri"
    def answered? = reason == :model
    def error? = reason == :api_error
  end

  # Aracı (TRIZ #24): alarm ile mühendis arasındaki karar noktası.
  # Model karar veremezse program onun yerine seçim yapmaz; alarm eskisi gibi insana gider.
  class Triage
    # Ölçümden önce seçildi, sonuçlara göre ayarlanmadı.
    MIN_PROBABILITY = 0.5
    NONE = "hicbiri"

    attr_reader :question, :last_error

    def initialize(client:, question: Question.load)
      @client = client
      @question = question
    end

    # @param alarms [Array<Alarm>] aynı alarmın şimdiye kadarki tekrarları
    def call(alarms) = ask(self.class.describe(alarms))

    def ask(state)
      judge(@client.decide(state:, question: @question))
    rescue DecisionClient::Error => e
      @last_error = e.message
      to_human(:api_error, nil)
    end

    # Doğru cevap (truth) ve senaryo kimliği bilerek metne girmez.
    def self.describe(alarms)
      first = alarms.first
      lines = alarms.map do |alarm|
        "- #{alarm.clock} [#{alarm.severity}] #{alarm.step.message}. Bağlam: #{alarm.step.context}"
      end
      ["Servis: #{first.scenario.service}", "Kontrol: #{first.scenario.check}",
       "Şu ana kadar #{alarms.size} alarm:", *lines].join("\n")
    end

    private

    def judge(decision)
      return to_human(:refused, decision) if decision.refused?
      return to_human(:none, decision) if decision.top.key == NONE
      return to_human(:unsure, decision) if decision.top_probability < MIN_PROBABILITY

      Verdict.new(action: decision.top.key, reason: :model, decision:)
    end

    def to_human(reason, decision) = Verdict.new(action: "cagri", reason:, decision:)
  end
end

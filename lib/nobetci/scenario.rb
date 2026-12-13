# frozen_string_literal: true

require "yaml"

module Nobetci
  Step = Data.define(:offset, :severity, :message, :context)

  # Elle yazılmış bir alarm hikâyesi ve doğru kararı (truth).
  Scenario = Data.define(:id, :service, :check, :truth, :start_range, :steps) do
    def self.load_all(path = File.expand_path("../../data/senaryolar.yml", __dir__))
      YAML.safe_load_file(path).map { |raw| from_hash(raw) }.freeze
    end

    def self.from_hash(raw)
      steps = raw.fetch("adimlar").map do |step|
        Step.new(offset: step.fetch("dk"), severity: step.fetch("seviye"),
                 message: step.fetch("mesaj"), context: step.fetch("baglam"))
      end
      from, to = raw.fetch("basla", [0, 440])
      new(id: raw.fetch("id"), service: raw.fetch("servis"), check: raw.fetch("kontrol"),
          truth: raw.fetch("dogru"), start_range: (from..to), steps: steps.freeze)
    end

    def real? = truth == "cagri"

    def alarms(start: 0)
      steps.map { |step| Alarm.new(minute: start + step.offset, scenario: self, step:) }
    end
  end

  # Nöbet sırasında çalan tek bir alarm.
  Alarm = Data.define(:minute, :scenario, :step) do
    def fingerprint = [scenario.service, scenario.check]
    def severity = step.severity
    def title = "#{scenario.service}/#{scenario.check}"
    def clock = Shift.clock(minute)
  end
end

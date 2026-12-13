# frozen_string_literal: true

module Nobetci
  # Bir politikanın tek alarma yaptığı işlem. outcome: :page | :ticket | :mute | :merged
  Handling = Data.define(:alarm, :outcome, :verdict) do
    def initialize(alarm:, outcome:, verdict: nil) = super

    def page? = outcome == :page
  end

  module Policies
    # ÖNCESİ: her alarm telefonu çaldırır.
    class EveryAlarm
      def name = "Öncesi: her alarm çağrı"
      def handle(alarm) = Handling.new(alarm:, outcome: :page)
    end

    # Alışılmış uzlaşma: eşiği yükselt. Sessizleşir ama yanlış etiketli olayları kaçırır.
    class CriticalOnly
      def name = "Uzlaşma: yalnız critical"
      def handle(alarm) = Handling.new(alarm:, outcome: alarm.severity == "critical" ? :page : :mute)
    end

    # Aynı alarmın tekrarlarını tek kayıtta toplar (TRIZ #5 Birleştirme).
    class Grouping
      WINDOW_MINUTES = 30
      Group = Struct.new(:alarms, :paged)

      def initialize
        @groups = {}
      end

      def group_for(alarm)
        group = @groups[alarm.fingerprint]
        fresh = group.nil? || alarm.minute - group.alarms.last.minute > WINDOW_MINUTES
        group = @groups[alarm.fingerprint] = Group.new([], false) if fresh
        group.alarms << alarm
        group
      end
    end

    # Ara adım: yalnızca birleştirme. Jev'in katkısını ayrı görmek için ölçülür.
    class MergeOnly
      def initialize
        @grouping = Grouping.new
      end

      def name = "Yalnız birleştirme"

      def handle(alarm)
        group = @grouping.group_for(alarm)
        return Handling.new(alarm:, outcome: :merged) if group.paged

        group.paged = true
        Handling.new(alarm:, outcome: :page)
      end
    end

    # SONRASI: birleştirme + Jev. Koşula göre ayırma: yalnızca "uyandır" kararı telefonu çaldırır.
    # Çağrılmamış bir alarm tekrar ederse yeni bilgiyle yeniden sorulur; böylece büyüyen olay sessiz kalmaz.
    class JevGate
      OUTCOMES = { "cagri" => :page, "bilet" => :ticket, "sustur" => :mute }.freeze

      def initialize(triage:)
        @triage = triage
        @grouping = Grouping.new
      end

      def name = "Sonrası: birleştirme + Jev"

      def handle(alarm)
        group = @grouping.group_for(alarm)
        return Handling.new(alarm:, outcome: :merged) if group.paged

        verdict = @triage.call(group.alarms)
        group.paged = verdict.page?
        Handling.new(alarm:, outcome: OUTCOMES.fetch(verdict.action), verdict:)
      end
    end
  end
end

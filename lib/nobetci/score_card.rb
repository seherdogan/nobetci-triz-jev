# frozen_string_literal: true

module Nobetci
  # Oyunun ceza kuralları: olayı kaçırmak, boşuna uyandırmaktan pahalıdır.
  class ScoreCard
    MISSED = 5
    NEEDLESS = 2
    MIXED_UP = 1

    Entry = Data.define(:scenario, :choice) do
      def missed? = scenario.real? && %w[bilet sustur].include?(choice)
      # "Hiçbiri" alarmı insana bırakır, yani telefon yine çalar.
      def needless? = !scenario.real? && %w[cagri hicbiri].include?(choice)
      def correct? = scenario.truth == choice

      def penalty
        return 0 if correct?
        return MISSED if missed?
        return NEEDLESS if needless?

        MIXED_UP
      end
    end

    attr_reader :entries

    def initialize
      @entries = []
    end

    def add(scenario, choice)
      Entry.new(scenario:, choice:).tap { |entry| @entries << entry }
    end

    def penalty = entries.sum(&:penalty)
    def correct = entries.count(&:correct?)

    def badges
      return [] if entries.empty?

      list = []
      list << "Gece Bekçisi (hiç olay kaçmadı)" if entries.none?(&:missed?)
      list << "Uyku Koruyucu (boşuna uyandırma yok)" if entries.none?(&:needless?)
      list << "Kusursuz Nöbet" if penalty.zero?
      list
    end
  end
end

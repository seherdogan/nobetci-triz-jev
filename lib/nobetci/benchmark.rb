# frozen_string_literal: true

require "json"

module Nobetci
  # Aynı nöbetleri her politikaya oynatır ve iki parametreyi karşılaştırır.
  class Benchmark
    MIN_RUNS = 5
    README_BLOCK = /(<!-- olcum:basla -->\n).*?(<!-- olcum:bitti -->)/m
    HEADERS = ["Politika", "Çağrı / nöbet", "Gürültü çağrısı", "Kaçan gerçek olay",
               "İlk çağrı gecikmesi", "En uzun sessizlik", "Jev kararı (medyan)"].freeze

    Row = Data.define(:name, :runs)

    attr_reader :rows, :seeds

    # @param triage [Triage, nil] nil ise Jev satırı "ölçülmedi" kalır
    def initialize(seeds:, scenarios: Scenario.load_all, triage: nil, model: nil)
      raise ArgumentError, "En az #{MIN_RUNS} koşu gerekir" if seeds.size < MIN_RUNS

      @seeds = seeds
      @shifts = seeds.map { |seed| Shift.generate(seed:, scenarios:) }
      @triage = triage
      @model = model
      @rows = []
    end

    def run
      factories = [-> { Policies::EveryAlarm.new }, -> { Policies::CriticalOnly.new }, -> { Policies::MergeOnly.new }]
      factories << -> { Policies::JevGate.new(triage: @triage) } if @triage
      @rows = factories.map do |factory|
        runs = @shifts.map do |shift|
          Simulator.run(shift, factory.call).tap { |metrics| yield factory.call.name, shift, metrics if block_given? }
        end
        Row.new(name: factory.call.name, runs:)
      end
      self
    end

    def jev_measured? = !@triage.nil?
    def errors = rows.sum { |row| row.runs.sum(&:errors) }

    def table_rows
      cells = rows.map { |row| summary(row) }
      cells << ["Sonrası: birleştirme + Jev", *Array.new(6, "ölçülmedi")] unless jev_measured?
      cells
    end

    def markdown
      lines = [HEADERS, HEADERS.map { "---" }, *table_rows].map { |cells| "| #{cells.join(' | ')} |" }
      "#{lines.join("\n")}\n\n#{note}\n"
    end

    def to_json(*)
      JSON.pretty_generate(
        model: jev_measured? ? @model : nil, seeds:,
        politikalar: rows.map { |row| { ad: row.name, kosular: row.runs.map(&:to_h) } }
      )
    end

    def self.update_readme(text, markdown)
      raise ArgumentError, "README'de ölçüm işaretleri yok" unless text.match?(README_BLOCK)

      text.sub(README_BLOCK) { "#{Regexp.last_match(1)}#{markdown}#{Regexp.last_match(2)}" }
    end

    def self.median(values)
      return nil if values.empty?

      sorted = values.sort
      middle = sorted.size / 2
      sorted.size.odd? ? sorted[middle] : (sorted[middle - 1] + sorted[middle]) / 2.0
    end

    private

    def summary(row)
      runs = row.runs
      missed = runs.sum { |run| run.missed.size }
      real = runs.sum(&:real_count)
      [
        row.name,
        spread(runs.map(&:pages)),
        spread(runs.map(&:noise_pages)),
        "%#{number(100.0 * missed / real)} (#{missed}/#{real})",
        unit(mean(runs.flat_map(&:delays)), "dk"),
        unit(mean(runs.map(&:longest_quiet)), "dk"),
        unit(self.class.median(runs.flat_map(&:latencies)), "ms")
      ]
    end

    def spread(values) = "#{number(mean(values))} (#{values.min}–#{values.max})"
    def mean(values) = values.empty? ? nil : values.sum.fdiv(values.size)
    def number(value) = format("%.1f", value).tr(".", ",")
    def unit(value, suffix) = value.nil? ? "—" : "#{number(value)} #{suffix}"

    def note
      base = "#{seeds.size} koşu, tohumlar #{seeds.join(', ')}; her politika aynı alarm akışını gördü. " \
             "Parantez içi en az–en çok."
      return "#{base} Jev satırı API anahtarı olmadan ölçülemez." unless jev_measured?

      unanswered = rows.last.runs.sum(&:unanswered)
      "#{base} Model: `#{@model}`. Jev'in karar veremeyip insana bıraktığı alarm: #{unanswered}."
    end
  end
end

# frozen_string_literal: true

module Nobetci
  # Bir politikanın bir nöbetteki ölçümü.
  Metrics = Data.define(:pages, :noise_pages, :real_count, :missed, :delays, :longest_quiet,
                        :latencies, :unanswered, :errors) do
    def self.measure(shift, handlings)
      pages = handlings.select(&:page?)
      first_page = pages.group_by { |page| page.alarm.scenario }.transform_values { |list| list.first.alarm.minute }
      caught, missed = shift.real_scenarios.partition { |scenario| first_page.key?(scenario) }
      first_alarm = shift.alarms.group_by(&:scenario).transform_values { |list| list.first.minute }
      verdicts = handlings.filter_map(&:verdict)

      new(
        pages: pages.size,
        noise_pages: pages.count { |page| !page.alarm.scenario.real? },
        real_count: shift.real_scenarios.size,
        missed: missed.map(&:id),
        delays: caught.map { |scenario| first_page.fetch(scenario) - first_alarm.fetch(scenario) },
        longest_quiet: longest_gap(pages.map { |page| page.alarm.minute }),
        latencies: verdicts.filter_map { |verdict| verdict.decision&.latency_ms },
        unanswered: verdicts.count { |verdict| !verdict.answered? },
        errors: verdicts.count(&:error?)
      )
    end

    def self.longest_gap(minutes)
      [0, *minutes.select { |minute| minute < Shift::MINUTES }, Shift::MINUTES]
        .each_cons(2).map { |from, to| to - from }.max
    end

    def missed_percent = real_count.zero? ? 0.0 : 100.0 * missed.size / real_count
    def mean_delay = delays.empty? ? nil : delays.sum.fdiv(delays.size)
  end

  # Politikayı nöbetin alarm akışında çalıştırır.
  module Simulator
    def self.run(shift, policy)
      handlings = shift.alarms.map do |alarm|
        policy.handle(alarm).tap { |handling| yield handling if block_given? }
      end
      Metrics.measure(shift, handlings)
    end
  end
end

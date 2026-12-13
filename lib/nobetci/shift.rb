# frozen_string_literal: true

module Nobetci
  # 23:00–07:00 arası bir gece nöbetinin alarm akışı.
  # Tohumlu rastgelelik yalnızca hangi alarmın saat kaçta çalacağını belirler; karar üretmez.
  Shift = Data.define(:seed, :alarms) do
    def self.generate(seed:, scenarios:)
      rng = Random.new(seed)
      real, other = scenarios.partition(&:real?)
      picked = real.sample(rng.rand(3..5), random: rng) + other.sample(14, random: rng)
      alarms = picked.flat_map { |scenario| scenario.alarms(start: rng.rand(scenario.start_range)) }
      new(seed:, alarms: alarms.sort_by { |alarm| [alarm.minute, alarm.scenario.id] }.freeze)
    end

    def self.clock(minute)
      total = ((23 * 60) + minute) % (24 * 60)
      format("%02d:%02d", total / 60, total % 60)
    end

    def scenarios = alarms.map(&:scenario).uniq
    def real_scenarios = scenarios.select(&:real?)
  end
  Shift::MINUTES = 480
end

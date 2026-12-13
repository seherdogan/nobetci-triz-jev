# frozen_string_literal: true

require "optparse"

module Nobetci
  class CLI
    ROOT = File.expand_path("../..", __dir__)
    ROUND_SIZE = 6
    REASONS = {
      none: "Jev \"Hiçbiri\" dedi", unsure: "Jev emin değil",
      refused: "Jev cevap vermedi", api_error: "Jev'e ulaşılamadı"
    }.freeze
    OUTCOMES = {
      page: ["ÇAĞRI", :red], ticket: ["bilet", :yellow], mute: ["sustu", :gray], merged: ["birleşti", :gray]
    }.freeze
    USAGE = <<~TEXT
      Kullanım:
        ruby nobetci.rb                   bir geceyi Jev ile canlı oynat, öncesiyle karşılaştır
        ruby nobetci.rb oyna              nöbetçi sensin: Jev ile aynı alarmlara karar ver
        ruby nobetci.rb sor "alarm metni" tek alarmı Jev'e sor
        ruby nobetci.rb olc [--yaz]       5 koşuluk ölçüm; --yaz README ve olcum/ dosyasını günceller
      Seçenekler: --tohum N (hangi gece), --kosu N (ölçüm koşusu, en az 5)
    TEXT

    # @param client_factory [#call] yalnızca Jev gerektiğinde çağrılır; anahtar yoksa KeyError verir
    def initialize(ui: UI.new, client_factory: -> { DecisionClient.from_env }, root: ROOT)
      @ui = ui
      @client_factory = client_factory
      @root = root
      @scenarios = Scenario.load_all
    end

    # @return [Integer] çıkış kodu
    def run(argv)
      options = { seed: 1, runs: Benchmark::MIN_RUNS, write: false }
      command, *rest = parser(options).parse(argv)
      case command
      when nil, "nobet" then night(options.fetch(:seed))
      when "oyna" then play(options.fetch(:seed))
      when "sor" then ask(rest.join(" "))
      when "olc" then measure(options)
      else usage
      end
    rescue KeyError => e
      raise unless e.key == "OPENROUTER_API_KEY"

      @ui.say("HATA: OPENROUTER_API_KEY tanımlı değil. Jev olmadan karar üretilmez.")
      1
    rescue OptionParser::ParseError, ArgumentError => e
      @ui.say("HATA: #{e.message}")
      1
    rescue EOFError, Interrupt
      @ui.say("\nNöbet yarıda bırakıldı.")
      0
    end

    private

    def parser(options)
      OptionParser.new do |opts|
        opts.on("--tohum N", Integer) { |value| options[:seed] = value }
        opts.on("--kosu N", Integer) { |value| options[:runs] = value }
        opts.on("--yaz") { options[:write] = true }
      end
    end

    def usage
      @ui.say(USAGE)
      1
    end

    def client = @client ||= @client_factory.call
    def triage = @triage ||= Triage.new(client:)

    # --- Canlı gece ---

    def night(seed)
      shift = Shift.generate(seed:, scenarios: @scenarios)
      gate = Policies::JevGate.new(triage:)
      @ui.say(@ui.paint("GECE NÖBETİ 23:00–07:00 · #{shift.alarms.size} alarm · model #{client.model}", :bold))
      after = Simulator.run(shift, gate) { |handling| log(handling) }
      before = Simulator.run(shift, Policies::EveryAlarm.new)
      threshold = Simulator.run(shift, Policies::CriticalOnly.new)
      compare([["Öncesi: her alarm çağrı", before], ["Uzlaşma: yalnız critical", threshold], [gate.name, after]])
      verdict_on(before, after)
      after.errors.zero? ? 0 : 1
    end

    def log(handling)
      text, color = OUTCOMES.fetch(handling.outcome)
      alarm = handling.alarm
      @ui.say("#{alarm.clock} #{@ui.paint(text.ljust(8), color)} #{alarm.title} [#{alarm.severity}] " \
              "#{alarm.step.message}#{decision_note(handling.verdict)}")
    end

    def decision_note(verdict)
      return "" if verdict.nil?
      return " · #{REASONS.fetch(:api_error)}: #{triage.last_error}" if verdict.error?

      timing = "#{verdict.decision.latency_ms.round} ms"
      return " · #{REASONS.fetch(verdict.reason)}, insana bırakıldı · #{timing}" unless verdict.answered?

      " · Jev #{percent(verdict.decision.top_probability)} · #{timing}"
    end

    def compare(pairs)
      @ui.say
      rows = pairs.map do |name, metrics|
        [name, metrics.pages, metrics.noise_pages, "#{metrics.missed.size}/#{metrics.real_count}",
         "#{metrics.longest_quiet} dk"]
      end
      @ui.table(["Politika", "Çağrı", "Gürültü çağrısı", "Kaçan olay", "En uzun sessizlik"], rows)
    end

    def verdict_on(before, after)
      @ui.say("Jev karar süresi: #{latency_text(after.latencies)}")
      if after.errors.positive?
        @ui.say(@ui.paint("#{after.errors} karar alınamadı; bu gece ölçüm sayılmaz.", :yellow))
        return
      end

      @ui.say("Çağrı: #{before.pages} → #{after.pages}. Kaçan gerçek olay: #{before.missed.size} → #{after.missed.size}.")
      @ui.say("Kaçanlar: #{after.missed.join(', ')}") if after.missed.any?
    end

    def latency_text(values)
      return "ölçülemedi" if values.empty?

      "medyan #{Benchmark.median(values).round} ms, en yavaş #{values.max.round} ms (#{values.size} karar)"
    end

    # --- Oyun ---

    def play(seed)
      triage # anahtar yoksa oyun başlamadan dur
      mine = ScoreCard.new
      jev = ScoreCard.new
      deck = @scenarios.shuffle(random: Random.new(seed)).each_slice(ROUND_SIZE).to_a
      deck.each.with_index(1) do |round, number|
        @ui.say(@ui.paint("\n=== TUR #{number}/#{deck.size} ===", :bold))
        round.each { |scenario| return 1 unless duel(scenario, mine, jev) }
        report(mine, jev)
        break if number == deck.size || !@ui.yes?("Sonraki tur? (e/h) ")
      end
      0
    end

    # Jev arka planda karar verir; cevabı sen seçene kadar gizli kalır.
    def duel(scenario, mine, jev)
      alarms = scenario.alarms(start: scenario.start_range.begin)
      pending = Thread.new { triage.call(alarms) }
      @ui.say("\n#{Triage.describe(alarms)}")
      options = triage.question.options
      options.each.with_index(1) { |option, index| @ui.say("  #{index}) #{option.label}") }
      choice, my_ms = @ui.choose("Kararın: ", options)
      verdict = pending.value
      if verdict.error?
        @ui.say(@ui.paint("#{triage.last_error}. Tur puanlanmadı.", :red))
        return false
      end

      jev_key = verdict.answered? ? verdict.action : Triage::NONE
      entries = [mine.add(scenario, choice.key), jev.add(scenario, jev_key)]
      @ui.say("Doğrusu: #{triage.question.option(scenario.truth).label}")
      @ui.say("Sen: #{choice.label}, ceza #{entries.first.penalty}, #{my_ms} ms")
      @ui.say("Jev: #{triage.question.option(jev_key).label} #{percent(verdict.decision.top_probability)}, " \
              "ceza #{entries.last.penalty}, #{verdict.decision.latency_ms.round} ms")
      true
    end

    def report(mine, jev)
      @ui.say(@ui.paint("\nKARNE", :bold))
      rows = [["Sen", mine], ["Jev", jev]].map do |name, card|
        [name, "#{card.correct}/#{card.entries.size}", card.entries.count(&:missed?),
         card.entries.count(&:needless?), card.penalty, card.badges.join(", ")]
      end
      @ui.table(["", "Doğru", "Kaçan olay", "Boşuna uyandırma", "Ceza", "Rozet"], rows)
    end

    # --- Tek alarm ---

    def ask(text)
      raise ArgumentError, "Alarm metni boş. Örnek: ruby nobetci.rb sor \"Disk %95 dolu\"" if text.strip.empty?

      verdict = triage.ask(text.encode(Encoding::UTF_8, invalid: :replace, undef: :replace))
      if verdict.error?
        @ui.say("HATA: #{triage.last_error}")
        return 1
      end

      verdict.decision.ranked.each { |option, probability| @ui.say("#{percent(probability).rjust(5)}  #{option.label}") }
      @ui.say(verdict.answered? ? "Karar: #{triage.question.option(verdict.action).label}" : "Karar yok: #{REASONS.fetch(verdict.reason)}. Alarm insana bırakıldı.")
      @ui.say("Karar süresi: #{verdict.decision.latency_ms.round} ms")
      0
    end

    # --- Ölçüm ---

    def measure(options)
      benchmark = Benchmark.new(seeds: (1..options.fetch(:runs)).to_a, scenarios: @scenarios,
                                triage: optional_triage, model: @client&.model)
      benchmark.run do |name, shift, metrics|
        @ui.say("#{name} · gece #{shift.seed}: #{metrics.pages} çağrı, kaçan #{metrics.missed.size}/#{metrics.real_count}")
      end
      @ui.say
      @ui.table(Benchmark::HEADERS, benchmark.table_rows)
      if benchmark.errors.positive?
        @ui.say(@ui.paint("#{benchmark.errors} karar alınamadı (#{triage.last_error}). Ölçüm geçersiz, yazılmadı.", :red))
        return 1
      end

      write(benchmark) if options.fetch(:write)
      0
    end

    def optional_triage
      triage
    rescue KeyError
      @ui.say(@ui.paint("OPENROUTER_API_KEY yok: Jev satırı ölçülmeyecek.", :yellow))
      nil
    end

    def write(benchmark)
      readme = File.join(@root, "README.md")
      updated = Benchmark.update_readme(File.read(readme, encoding: "UTF-8"), benchmark.markdown)
      File.write(readme, updated, mode: "wb")
      File.write(File.join(@root, "olcum", "sonuc.json"), "#{benchmark.to_json}\n", mode: "wb")
      @ui.say("README.md ve olcum/sonuc.json güncellendi.")
    end

    def percent(value) = "%#{(value * 100).round}"
  end
end

# frozen_string_literal: true

module Nobetci
  # Terminal G/Ç ve ANSI renkleri. NO_COLOR ortam değişkeni varsa renk kapanır.
  class UI
    COLORS = {
      red: 31, green: 32, yellow: 33, blue: 34, magenta: 35, cyan: 36, gray: 90, bold: 1
    }.freeze

    attr_reader :input, :output

    def initialize(input: $stdin, output: $stdout, color: nil)
      @input = input
      @output = output
      @color = color.nil? ? default_color? : color
    end

    def paint(text, *styles)
      return text.to_s unless @color

      codes = styles.map { |style| COLORS.fetch(style) }.join(";")
      "\e[#{codes}m#{text}\e[0m"
    end

    def say(text = "") = output.puts(text)

    def ask(prompt)
      output.print(paint(prompt, :bold))
      line = input.gets
      raise EOFError, "Girdi sona erdi" if line.nil?

      # Windows konsolu (cp857/IBM437) girdisini güvenle UTF-8'e çevir.
      line.encode(Encoding::UTF_8, invalid: :replace, undef: :replace).strip
    end

    # Numaralı listeden seçim. Geçersiz girişte tekrar sorar.
    # @return [Array(Object, Float)] seçilen öğe ve karar süresi (ms)
    def choose(prompt, items)
      started = now_ms
      loop do
        answer = ask(prompt)
        index = Integer(answer, exception: false)
        return [items[index - 1], (now_ms - started).round] if index&.between?(1, items.size)

        say(paint("  Lütfen 1 ile #{items.size} arasında bir sayı gir.", :yellow))
      end
    end

    def yes?(prompt)
      %w[e evet y yes].include?(ask(prompt).downcase)
    end

    # Sabit genişlikli tablo; ANSI kodlarını genişlik hesabına katmaz.
    def table(headers, rows)
      all = [headers] + rows
      widths = headers.each_index.map { |i| all.map { |row| visible_length(row[i]) }.max }
      line = "+" + widths.map { |w| "-" * (w + 2) }.join("+") + "+"

      say(line)
      say(format_row(headers.map { |h| paint(h, :bold) }, widths))
      say(line)
      rows.each { |row| say(format_row(row, widths)) }
      say(line)
    end

    private

    def default_color?
      ENV["NO_COLOR"].nil? && output.respond_to?(:tty?) && output.tty?
    end

    def now_ms = Process.clock_gettime(Process::CLOCK_MONOTONIC, :float_millisecond)

    def visible_length(text) = text.to_s.gsub(/\e\[[\d;]*m/, "").length

    def format_row(cells, widths)
      padded = cells.each_with_index.map do |cell, i|
        cell.to_s + (" " * (widths[i] - visible_length(cell)))
      end
      "| " + padded.join(" | ") + " |"
    end
  end
end

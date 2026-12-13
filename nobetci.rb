#!/usr/bin/env ruby
# frozen_string_literal: true

# Gece nöbetindeki mühendisi gürültüden koruyan alarm kapısı.
# Çalıştırma: OPENROUTER_API_KEY=... ruby nobetci.rb

require_relative "lib/nobetci"

$stdout.set_encoding(Encoding::UTF_8)
$stdout.sync = true

exit Nobetci::CLI.new.run(ARGV)

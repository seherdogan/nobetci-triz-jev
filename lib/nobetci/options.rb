# frozen_string_literal: true

require "yaml"

module Nobetci
  Option = Data.define(:key, :label, :description)

  # data/secenekler.yml içindeki kapalı uçlu soru.
  Question = Data.define(:id, :instructions, :options) do
    def self.load(path = File.expand_path("../../data/secenekler.yml", __dir__))
      raw = YAML.safe_load_file(path)
      options = raw.fetch("secenekler").map do |key, option|
        Option.new(key:, label: option.fetch("etiket"), description: option.fetch("aciklama"))
      end
      new(id: raw.fetch("id"), instructions: raw.fetch("talimat"), options: options.freeze)
    end

    def option(key) = options.find { |candidate| candidate.key == key }
  end
end

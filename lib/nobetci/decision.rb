# frozen_string_literal: true

module Nobetci
  # Jev'in tek bir alarma verdiği cevap. probabilities: { Option => Float }
  Decision = Data.define(:probabilities, :latency_ms, :refused) do
    def initialize(probabilities: {}, latency_ms: 0.0, refused: false) = super

    def ranked = probabilities.sort_by { |option, probability| [-probability, option.key] }
    def top = ranked.first&.first
    def top_probability = ranked.first&.last || 0.0
    def refused? = refused
  end
end

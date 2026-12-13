# frozen_string_literal: true

require "net/http"
require "uri"
require "json"
require "openssl"
require_relative "options"
require_relative "decision"

module Nobetci
  # System 1 karar modeli (TypeSafe Jev) istemcisi: OpenRouter Decisions API.
  class DecisionClient
    class Error < StandardError; end

    DEFAULT_URL = "https://openrouter.ai/api/alpha/decisions"
    DEFAULT_MODEL = "typesafe/jev-1.14"

    # Bağlantıyı açık tutar: TLS el sıkışması her alarmda değil bir kez ödenir.
    class NetHttpTransport
      def initialize(open_timeout: 5, read_timeout: 20)
        @open_timeout = open_timeout
        @read_timeout = read_timeout
        @lock = Mutex.new
      end

      # @return [Array(Integer, String)] HTTP durum kodu ve gövde
      def post(uri, headers, body)
        @lock.synchronize do
          request = Net::HTTP::Post.new(uri, headers)
          request.body = body
          response = connection(uri).request(request)
          [response.code.to_i, response.body.to_s.dup.force_encoding(Encoding::UTF_8)]
        rescue StandardError
          @http = nil
          raise
        end
      end

      private

      def connection(uri)
        @http ||= Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https",
                                  open_timeout: @open_timeout, read_timeout: @read_timeout,
                                  keep_alive_timeout: 20)
      end
    end

    # API anahtarı koda gömülmez; yoksa KeyError yükselir.
    def self.from_env(env = ENV, transport: NetHttpTransport.new)
      new(
        api_key: env.fetch("OPENROUTER_API_KEY"),
        model: env.fetch("JEV_MODEL", DEFAULT_MODEL),
        url: env.fetch("DECISIONS_URL", DEFAULT_URL),
        transport:
      )
    end

    attr_reader :model

    def initialize(api_key:, model: DEFAULT_MODEL, url: DEFAULT_URL, transport: NetHttpTransport.new,
                   clock: -> { Process.clock_gettime(Process::CLOCK_MONOTONIC, :float_millisecond) })
      raise ArgumentError, "API anahtarı boş olamaz" if api_key.to_s.strip.empty?

      @api_key = api_key
      @model = model
      @uri = URI(url)
      @transport = transport
      @clock = clock
    end

    # @param state [String] alarmın metni
    # @param question [Question]
    # @return [Decision]
    def decide(state:, question:)
      body = JSON.generate(request_body(state:, question:))
      started = @clock.call
      status, raw = @transport.post(@uri, headers, body)
      latency_ms = (@clock.call - started).round(1)

      payload = parse_json(raw)
      raise Error, error_message(status, payload) unless (200..299).cover?(status)

      build_decision(question, payload, latency_ms)
    rescue SocketError, SystemCallError, Timeout::Error, IOError, OpenSSL::SSL::SSLError => e
      raise Error, "Karar modeline ulaşılamadı (#{e.class})"
    end

    def request_body(state:, question:)
      criteria = question.options.to_h { |option| [option.key, "#{option.label}: #{option.description}"] }
      {
        model: @model,
        state:,
        questions: { question.id => { type: "choice", instructions: question.instructions, criteria: } }
      }
    end

    private

    def headers
      { "Authorization" => "Bearer #{@api_key}", "Content-Type" => "application/json" }
    end

    def parse_json(raw)
      payload = JSON.parse(raw)
      raise Error, "Karar modeli beklenmeyen bir yanıt döndürdü" unless payload.is_a?(Hash)

      payload
    rescue JSON::ParserError
      raise Error, "Karar modeli geçersiz JSON döndürdü"
    end

    def error_message(status, payload)
      error = payload["error"]
      detail = error.is_a?(Hash) ? error["message"] : error
      "Karar modeli HTTP #{status} döndürdü: #{detail || 'ayrıntı yok'}"
    end

    # Olasılık gelmediyse uydurulmaz: cevap "reddedildi" sayılır.
    def build_decision(question, payload, latency_ms)
      answer = payload.dig("answers", question.id)
      raw = answer.is_a?(Hash) && answer["type"] != "refusal" ? answer["probabilities"] : nil
      probabilities = known_probabilities(question, raw || {})
      Decision.new(probabilities:, latency_ms:, refused: probabilities.empty?)
    end

    def known_probabilities(question, raw)
      raw.filter_map do |key, probability|
        option = question.option(key)
        [option, probability.to_f] if option && probability.is_a?(Numeric)
      end.to_h
    end
  end
end

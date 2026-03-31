# frozen_string_literal: true

require "json"

module SifenRb
  class Response
    attr_reader :raw, :http_status, :body

    def initialize(body:, http_status:, raw: nil)
      @body = body
      @http_status = http_status
      @raw = normalize_raw(raw || parse_body(body))
    end

    def success?
      return false unless http_status == 200
      return false if rejected?

      s = sifen_status.to_s
      s.empty? || s.casecmp("aprobado").zero? || s.casecmp("aceptado").zero?
    end

    def cdc
      v = dig_first(%w[dCDC dCodigoCDC CDC cdc])
      v&.to_s
    end

    def sifen_status
      dig_first(%w[dEstRes estado estadoResultado dEstado status])&.to_s
    end

    def rejected?
      sifen_status.to_s.casecmp("rechazado").zero?
    end

    private

    def normalize_raw(h)
      case h
      when Hash
        h.each_with_object({}) { |(k, v), m| m[k.to_s] = v }
      else
        { "parsed" => h }
      end
    end

    def parse_body(body)
      return {} if body.nil? || body.empty?

      s = body.strip
      return JSON.parse(s) if s.start_with?("{", "[")

      doc = Nokogiri::XML(s) { |c| c.noblanks }
      root = doc.root
      return {} unless root

      hash = {}
      root.elements.each { |el| hash[el.name] = el.text.strip }
      hash
    rescue JSON::ParserError, Nokogiri::XML::SyntaxError
      { "raw" => body }
    end

    def dig_first(keys)
      keys.each do |k|
        v = raw[k] || raw[k.to_sym]
        return v if v
      end
      nil
    end
  end
end

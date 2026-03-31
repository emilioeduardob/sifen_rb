# frozen_string_literal: true

require "net/http"
require "uri"
require "json"

module SifenRb
  class Client
    MAX_RETRIES = 2
    BACKOFF = 1

    def initialize(configuration = nil)
      @configuration = configuration || SifenRb.configuration
    end

    def submit(document)
      csc_key = @configuration.csc_key
      raise(ConfigurationError, "csc_key is required") if csc_key.nil? || csc_key.to_s.empty?

      unsigned = XmlBuilder.new(document, csc_key: csc_key).unsigned_rde_xml
      cdc = document.build_cdc(csc_key: csc_key)
      signed = Signer.new(@configuration).sign(
        unsigned,
        cdc: cdc,
        qr_options: { ruc: @configuration.ruc }
      )
      post_xml("/sync/recibe", signed)
    end

    def submit_batch(documents)
      lote = Lote.new(documents: Array(documents), configuration: @configuration)
      post_xml("/sync/recibe-lote", lote.to_xml_body)
    end

    def query(cdc:)
      uri = URI.join(@configuration.base_url + "/", "consulta")
      uri.query = URI.encode_www_form("cdc" => cdc)
      get(uri)
    end

    def cancel(cdc:, reason_code:, reason:)
      uri = URI.join(@configuration.base_url + "/", "evento")
      body = Event.cancel_body(cdc: cdc, reason_code: reason_code, reason: reason)
      post_json(uri, body)
    end

    def validate_ruc(ruc:)
      uri = URI.join(@configuration.base_url + "/", "consulta-ruc")
      uri.query = URI.encode_www_form("ruc" => ruc)
      res = get(uri)
      ok = res.success? && res.raw.fetch("valid", true) != false
      {
        valid: ok,
        razon_social: res.raw["razonSocial"] || res.raw["dRazonSocial"] || res.raw["razon_social"] || ""
      }
    end

    private

    def post_xml(path, xml)
      uri = URI.join(@configuration.base_url + "/", path.sub(%r{\A/}, ""))
      req = Net::HTTP::Post.new(uri)
      req["Content-Type"] = "application/xml; charset=utf-8"
      req.body = xml
      request_with_retries(uri, req)
    end

    def post_json(uri, hash)
      req = Net::HTTP::Post.new(uri)
      req["Content-Type"] = "application/json; charset=utf-8"
      req.body = JSON.generate(hash)
      request_with_retries(uri, req)
    end

    def get(uri)
      req = Net::HTTP::Get.new(uri)
      request_with_retries(uri, req)
    end

    def request_with_retries(uri, req)
      attempts = 0
      loop do
        begin
          res = http_request(uri, req)
        rescue Errno::ECONNRESET, Errno::ETIMEDOUT, Net::OpenTimeout, Net::ReadTimeout
          attempts += 1
          raise if attempts > MAX_RETRIES

          sleep(BACKOFF)
          next
        end

        code = res.code.to_i
        if code >= 500 && attempts < MAX_RETRIES
          attempts += 1
          sleep(BACKOFF)
          next
        end
        return handle_response(res)
      end
    end

    def http_request(uri, req)
      log_debug("#{req.method} #{uri.request_uri}")
      Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https",
                      read_timeout: @configuration.timeout,
                      open_timeout: @configuration.timeout) do |http|
        http.request(req)
      end
    end

    def handle_response(res)
      body = res.body.to_s
      parsed = Response.new(body: body, http_status: res.code.to_i)

      if res.code.to_i >= 500
        raise(
          ApiError.new(
            "SET HTTP #{res.code}",
            http_status: res.code.to_i,
            sifen_status: parsed.sifen_status
          )
        )
      end

      if res.code.to_i >= 400
        raise(
          ApiError.new(
            "SET HTTP #{res.code}: #{body[0, 500]}",
            http_status: res.code.to_i,
            sifen_status: parsed.sifen_status
          )
        )
      end

      parsed
    end

    def log_debug(msg)
      @configuration.logger&.debug("[SifenRb] #{msg}")
    end
  end
end

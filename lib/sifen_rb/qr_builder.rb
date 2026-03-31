# frozen_string_literal: true

require "uri"

module SifenRb
  class QrBuilder
    EKUATIA_QR_HOST = "https://ekuatia.set.gov.py/consultas/qr"

    class << self
      def build(cdc:, ruc:, extra: {})
        uri = URI(EKUATIA_QR_HOST)
        params = { cdc: cdc, ruc: ruc }.merge(extra)
        uri.query = URI.encode_www_form(params)
        uri.to_s
      end

      # dCarQR must be 100–600 chars (DE_v150 tgCamFuFD). Use URL plus padding if needed.
      def qr_payload_string(cdc:, ruc:, extra: {})
        url = build(cdc: cdc, ruc: ruc, extra: extra)
        return url if url.length >= 100

        url.ljust(100, "X")
      end
    end
  end
end

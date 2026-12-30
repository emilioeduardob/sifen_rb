# frozen_string_literal: true

require "digest"

module SifenRb
  # URL of the KuDE's QR, Manual Técnico v150 section 13.8. The values must be the
  # ones in the signed XML, and cHashQR proves the issuer: it is the SHA-256 of the
  # other parameters followed by the secret CSC, which never travels in the URL.
  class QrBuilder
    VERSION = 150
    BASE_URLS = {
      test: "https://ekuatia.set.gov.py/consultas-test/qr",
      production: "https://ekuatia.set.gov.py/consultas/qr"
    }.freeze

    class << self
      # receptor_key is :dRucRec when the buyer has a RUC and :dNumIDRec otherwise.
      def build(environment:, cdc:, issued_at:, receptor_key:, receptor_id:, total:, total_iva:,
                items_count:, digest_value:, csc_id:, csc:)
        data = [
          ["nVersion", VERSION],
          ["Id", cdc],
          ["dFeEmiDE", hex(issued_at)],
          [receptor_key, presence(receptor_id)],
          ["dTotGralOpe", presence(total)],
          ["dTotIVA", presence(total_iva)],
          ["cItems", items_count],
          ["DigestValue", hex(digest_value)],
          ["IdCSC", csc_id.to_s.rjust(4, "0")]
        ].map { |key, value| "#{key}=#{value}" }.join("&")

        base = BASE_URLS[environment.to_sym] || raise(ConfigurationError, "environment must be :test or :production")
        "#{base}?#{data}&cHashQR=#{Digest::SHA256.hexdigest(data + csc.to_s)}"
      end

      private

      def hex(text)
        text.to_s.unpack1("H*")
      end

      # The manual asks for "0" in the fields that have no value.
      def presence(value)
        value.to_s.empty? ? "0" : value
      end
    end
  end
end

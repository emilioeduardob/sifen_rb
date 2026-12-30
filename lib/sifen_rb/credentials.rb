# frozen_string_literal: true

require "openssl"

module SifenRb
  # Clave y certificado del emisor a partir del .p12 (bytes) y su contraseña. Todo queda en
  # memoria (nunca se escribe a disco); también arma el contexto TLS para la autenticación
  # mutua con SIFEN (TLS 1.2, manual §7.4).
  class Credentials
    class Missing < SifenRb::Error; end

    MIN_TLS_VERSION = OpenSSL::SSL::TLS1_2_VERSION

    def initialize(p12:, password:)
      @p12 = p12
      @password = password
    end

    def certificate_present? = !(@p12.nil? || @p12.empty?)

    def private_key = bundle.private_key
    def certificate = bundle.certificate
    def ca_certificates = bundle.ca_certificates

    def ssl_context
      OpenSSL::SSL::SSLContext.new.tap do |ctx|
        ctx.min_version = MIN_TLS_VERSION
        ctx.cert = certificate
        ctx.key = private_key
        ctx.extra_chain_cert = ca_certificates if ca_certificates.any?
        ctx.verify_mode = OpenSSL::SSL::VERIFY_PEER
      end
    end

    private

    def bundle
      @bundle ||= begin
        raise Missing, "No hay un certificado cargado" unless certificate_present?

        Certificate.open(@p12, @password)
      end
    end
  end
end

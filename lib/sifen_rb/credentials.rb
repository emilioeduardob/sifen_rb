# frozen_string_literal: true

require "openssl"

module SifenRb
  # Clave y certificado del emisor a partir del .p12 (bytes) y su contraseña. Todo queda en
  # memoria (nunca se escribe a disco). Sirven para firmar y para la autenticación mutua con SIFEN.
  class Credentials
    class Missing < SifenRb::Error; end

    def initialize(p12:, password:)
      @p12 = p12
      @password = password
    end

    def certificate_present? = !(@p12.nil? || @p12.empty?)

    def private_key = bundle.private_key
    def certificate = bundle.certificate
    def ca_certificates = bundle.ca_certificates

    private

    def bundle
      @bundle ||= begin
        raise Missing, "No hay un certificado cargado" unless certificate_present?

        Certificate.open(@p12, @password)
      end
    end
  end
end

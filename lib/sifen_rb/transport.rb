# frozen_string_literal: true

require "net/http"
require "openssl"
require "uri"

module SifenRb
  # POST SOAP 1.2 a un web service de SIFEN con TLS mutuo. Es la única capa que abre
  # sockets; el resto del código (y los specs) la usa o la reemplaza.
  class Transport
    class Error < SifenRb::Error; end

    OPEN_TIMEOUT = 10
    READ_TIMEOUT = 30

    def self.post(url, body, credentials)
      uri = URI.parse(url)
      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = true
      http.ssl_version = :TLSv1_2
      http.open_timeout = OPEN_TIMEOUT
      http.read_timeout = READ_TIMEOUT
      context = credentials.ssl_context
      http.cert = context.cert
      http.key = context.key
      http.extra_chain_cert = context.extra_chain_cert if context.extra_chain_cert

      request = Net::HTTP::Post.new(uri.request_uri, "Content-Type" => "application/soap+xml; charset=utf-8")
      request.body = body
      http.request(request)
    rescue OpenSSL::SSL::SSLError => e
      raise Error, "Falló la conexión TLS con SIFEN (¿certificado rechazado?): #{e.message}"
    rescue Net::OpenTimeout, Net::ReadTimeout, SocketError, SystemCallError => e
      raise Error, "No se pudo conectar con SIFEN: #{e.message}"
    end
  end
end

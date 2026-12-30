# frozen_string_literal: true

module SifenRb
  # URLs de los web services de SIFEN (manual técnico v150 §7.10) y del QR (§13.8).
  # El manual escribe "recibe.wsd" para la recepción síncrona de test; es casi seguro
  # una errata y aquí se usa "recibe.wsdl" hasta verificarlo con el WSDL real.
  # Cada URL puede sobrescribirse (Setting#endpoint_overrides).
  module Endpoints
    HOSTS = {
      "test" => "https://sifen-test.set.gov.py",
      "production" => "https://sifen.set.gov.py"
    }.freeze

    QR_URLS = {
      "test" => "https://ekuatia.set.gov.py/consultas-test/qr?",
      "production" => "https://ekuatia.set.gov.py/consultas/qr?"
    }.freeze

    PATHS = {
      reception: "/de/ws/sync/recibe.wsdl",
      batch_reception: "/de/ws/async/recibe-lote.wsdl",
      events: "/de/ws/eventos/evento.wsdl",
      query: "/de/ws/consultas/consulta.wsdl",
      batch_query: "/de/ws/consultas/consulta-lote.wsdl",
      ruc_query: "/de/ws/consultas/consulta-ruc.wsdl"
    }.freeze

    module_function

    def url(environment, service)
      host = HOSTS.fetch(environment.to_s) { raise ArgumentError, "Ambiente SIFEN desconocido: #{environment.inspect}" }
      host + PATHS.fetch(service)
    end

    def qr_url(environment) = QR_URLS.fetch(environment.to_s)

    # Página donde se consulta un documento por su CDC.
    def verification_url(environment) = qr_url(environment).delete_suffix("qr?")
  end
end

# frozen_string_literal: true

require "securerandom"

module SifenRb
  # Código de Control (CDC) de un DE: 44 dígitos (manual técnico v150 §10.1):
  #
  #   tipo de documento (2) | RUC emisor (8) | DV (1) | establecimiento (3) |
  #   punto de expedición (3) | número (7) | tipo de contribuyente (1) |
  #   fecha de emisión AAAAMMDD (8) | tipo de emisión (1) | código de seguridad (9) |
  #   DV módulo 11 del CDC (1)
  #
  # El CDC también es el atributo Id del DE, lo que firma la Signature y lo que
  # imprime el KuDE en grupos de cuatro.
  module Cdc
    LENGTH = 44
    PATTERN = /\A\d{44}\z/

    module_function

    def build(document_type:, ruc:, ruc_check_digit:, establishment:, expedition_point:, number:,
              taxpayer_type:, date:, security_code:, emission_type: 1)
      body = [
        pad(document_type, 2), pad(ruc, 8), pad(ruc_check_digit, 1), pad(establishment, 3),
        pad(expedition_point, 3), pad(number, 7), pad(taxpayer_type, 1), date.strftime("%Y%m%d"),
        pad(emission_type, 1), pad(security_code, 9)
      ].join

      body + Modulo11.digit(body).to_s
    end

    def valid?(cdc)
      cdc.to_s.match?(PATTERN) && Modulo11.digit(cdc[0, LENGTH - 1]).to_s == cdc[-1]
    end

    # Grupos de 4 dígitos, como se imprime el CDC.
    def groups(cdc) = cdc.to_s.scan(/.{1,4}/)

    # "0144 4444 0170 0100 1001 4528 2201 7012 5158 7326 0988"
    def formatted(cdc) = groups(cdc).join(" ")

    # Número de documento con los 7 dígitos con los que va en el XML y se imprime.
    def document_number(number) = number.to_s.rjust(7, "0")

    # 9 dígitos aleatorios, no secuenciales (000000001–999999999) y distintos del número
    # de documento (manual §10.3).
    def generate_security_code(number:)
      loop do
        code = pad(SecureRandom.random_number(1..999_999_999), 9)
        return code unless code.to_i == number.to_i
      end
    end

    def pad(value, length)
      digits = value.to_s
      raise ArgumentError, "#{digits.inspect} no es numérico" unless digits.match?(/\A\d+\z/)
      raise ArgumentError, "#{digits.inspect} excede #{length} dígitos" if digits.length > length

      digits.rjust(length, "0")
    end
    private_class_method :pad
  end
end

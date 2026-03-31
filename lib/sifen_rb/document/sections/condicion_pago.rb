# frozen_string_literal: true

module SifenRb
  module Document
    module Sections
      module CondicionPago
        PAYMENT_MAP = {
          efectivo: [1, "Efectivo"],
          cheque: [2, "Cheque"],
          tarjeta_credito: [3, "Tarjeta de crédito"],
          tarjeta_debito: [4, "Tarjeta de débito"],
          transferencia: [5, "Transferencia"],
          giro: [6, "Giro"],
          billetera_electronica: [7, "Billetera electrónica"]
        }.freeze

        module_function

        def payment_code(key)
          k = key.to_sym
          raise(XmlBuildError, "unknown payment_method: #{key.inspect}") unless PAYMENT_MAP[k]

          PAYMENT_MAP[k]
        end
      end
    end
  end
end

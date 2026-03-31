# frozen_string_literal: true

module SifenRb
  module Document
    class Factura < Base
      def tipo_documento
        1
      end

      def d_des_ti_de
        "Factura electrónica"
      end
    end
  end
end

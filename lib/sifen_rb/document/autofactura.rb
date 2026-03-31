# frozen_string_literal: true

module SifenRb
  module Document
    class Autofactura < Base
      attr_reader :autofactura_vendedor

      def initialize(autofactura_vendedor:, **attrs)
        @autofactura_vendedor = autofactura_vendedor
        super(**attrs)
      end

      def tipo_documento
        4
      end

      def d_des_ti_de
        "Autofactura electrónica"
      end
    end
  end
end

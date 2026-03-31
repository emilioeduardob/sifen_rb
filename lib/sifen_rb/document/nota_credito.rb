# frozen_string_literal: true

module SifenRb
  module Document
    class NotaCredito < Base
      attr_reader :motivo_codigo, :motivo_descripcion

      def initialize(motivo_codigo: 1, motivo_descripcion: "Devolución", **attrs)
        @motivo_codigo = motivo_codigo
        @motivo_descripcion = motivo_descripcion
        super(**attrs)
      end

      def tipo_documento
        5
      end

      def d_des_ti_de
        "Nota de crédito electrónica"
      end
    end
  end
end

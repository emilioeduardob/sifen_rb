# frozen_string_literal: true

module SifenRb
  module Document
    class NotaDebito < Base
      attr_reader :motivo_codigo, :motivo_descripcion

      def initialize(motivo_codigo: 1, motivo_descripcion: "Ajuste", **attrs)
        @motivo_codigo = motivo_codigo
        @motivo_descripcion = motivo_descripcion
        super(**attrs)
      end

      def tipo_documento
        6
      end

      def d_des_ti_de
        "Nota de débito electrónica"
      end
    end
  end
end

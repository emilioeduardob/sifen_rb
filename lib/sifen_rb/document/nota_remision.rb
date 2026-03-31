# frozen_string_literal: true

module SifenRb
  module Document
    class NotaRemision < Base
      attr_reader :motivo_nr_codigo, :motivo_nr_descripcion, :resp_emision_nr, :resp_emision_nr_descripcion

      def initialize(
        motivo_nr_codigo: 1,
        motivo_nr_descripcion: "Traslado",
        resp_emision_nr: 1,
        resp_emision_nr_descripcion: "Emisor del documento",
        **attrs
      )
        @motivo_nr_codigo = motivo_nr_codigo
        @motivo_nr_descripcion = motivo_nr_descripcion
        @resp_emision_nr = resp_emision_nr
        @resp_emision_nr_descripcion = resp_emision_nr_descripcion
        super(**attrs)
      end

      def tipo_documento
        7
      end

      def d_des_ti_de
        "Nota de remisión electrónica"
      end
    end
  end
end

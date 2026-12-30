# frozen_string_literal: true

module SifenRb
  module Export
    # Datos de exportación de una factura (NT 007, campo dInfoFisc), en el orden que pide la nota.
    # Se guardan en invoices.export_data con estas claves.
    module Data
      FIELDS = {
        "negotiation_terms" => "Condición de Negociación",
        "destination_country" => "País de Destino",
        "carrier" => "Empresa Fletera o Exportador Nacional",
        "transport_agent" => "Agente de Transporte",
        "payment_instructions" => "Instrucciones de Pago",
        "bill_of_lading" => "N° de Conocimiento de Embarque",
        "cargo_manifest" => "N° de Manifiesto Internacional de Carga",
        "barge_details" => "Barcaza o Remolcador",
        "additional_info" => "Otras informaciones"
      }.freeze
      REQUIRED = %w[negotiation_terms destination_country carrier].freeze
      # dInfoFisc admite hasta 3000 caracteres y ningún salto de línea (tipo tdInfoFisc del XSD).
      MAX_LENGTH = 3000
      SEPARATOR = " | "

      # Solo las claves conocidas, sin saltos de línea ni el separador, y sin vacíos. El país de
      # destino va como código ISO.
      def self.normalize(data)
        data.to_h.transform_keys(&:to_s).slice(*FIELDS.keys)
            .transform_values { |value| Util.squish(value.to_s.tr("|", "/")) }
            .reject { |_, value| value.empty? }
            .tap { |h| h["destination_country"] = h["destination_country"].upcase if h.key?("destination_country") }
      end

      # Pares [etiqueta, valor] a informar, encabezados por el tipo de operación.
      def self.rows(data)
        rows = FIELDS.filter_map do |key, label|
          value = data.to_h[key]
          next if Util.blank?(value)

          [ label, key == "destination_country" ? Countries.name_of(value) || value : value ]
        end
        [ [ "Tipo de Operación", Rules::OPERATION_LABEL ], *rows ]
      end

      def self.info_text(data) = rows(data).map { |label, value| "#{label}: #{value}" }.join(SEPARATOR)
    end
  end
end

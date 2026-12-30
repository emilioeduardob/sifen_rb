# frozen_string_literal: true

module SifenRb
  module Export
    # Lo que le falta a una factura de exportación para que SIFEN y el XSD la acepten, en español y
    # listo para mostrar.
    module Checks
      # dNomRec exige de 4 a 255 caracteres.
      MIN_NAME_LENGTH = 4

      module_function

      def client(name:, address:, country:)
        issues = []
        if name.to_s.strip.length < MIN_NAME_LENGTH
          issues << "Exportación: falta el nombre del cliente (al menos #{MIN_NAME_LENGTH} caracteres)"
        end
        issues << "Exportación: falta la dirección del cliente" if Util.blank?(address)
        issues << "Exportación: elija el país del cliente" unless Countries.all.key?(country)
        issues
      end

      # +data+: el hash de Data.normalize.
      def data(data)
        issues = Data::REQUIRED.select { |key| Util.blank?(data[key]) }.map { |key| "Exportación: falta #{Data::FIELDS.fetch(key)}" }
        destination = data["destination_country"]
        if !Util.blank?(destination) && !Countries.foreign.key?(destination)
          issues << "Exportación: el país de destino no es válido"
        end
        if Data.info_text(data).length > Data::MAX_LENGTH
          issues << "Exportación: los datos superan los #{Data::MAX_LENGTH} caracteres"
        end
        issues
      end
    end
  end
end

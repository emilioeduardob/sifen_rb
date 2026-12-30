# frozen_string_literal: true

module SifenRb
  module Export
    # Decisiones tributarias de una venta de exportación, en un solo lugar porque las dos primeras
    # todavía las tiene que confirmar el contador (ver el README, "Estado de verificación").
    module Rules
      # Los ítems salen exentos y el precio del sistema no cambia.
      ITEM_VAT_RATE = 0

      # D202: el manual v150 solo admite un país distinto de PRY con B2F (4), que describe como
      # "servicios"; con B2C el país tendría que ser Paraguay, lo que sería falso para una exportación.
      SIFEN_OPERATION_TYPE = 4

      OPERATION_LABEL = "Exportación"
    end
  end
end

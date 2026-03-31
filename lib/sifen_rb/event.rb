# frozen_string_literal: true

module SifenRb
  module Event
    module_function

    def cancel_body(cdc:, reason_code:, reason:)
      {
        cdc: cdc,
        motivo: reason_code,
        descripcion: reason
      }
    end
  end
end

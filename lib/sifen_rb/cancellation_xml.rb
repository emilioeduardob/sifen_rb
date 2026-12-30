# frozen_string_literal: true

module SifenRb
  # XML del evento de cancelación de un DE (manual técnico v150 §11.1.2): el CDC y el motivo. El Id
  # del <rEve> es el número del evento (1 a 9999999999). Sigue Evento_v150.xsd.
  module CancellationXml
    module_function

    def build(event_id:, cdc:, reason:, signed_at:)
      EventXml.build(event_id: event_id, signed_at: signed_at) do |xml|
        xml.rGeVeCan do
          xml.Id cdc
          xml.mOtEve reason
        end
      end
    end
  end
end

# frozen_string_literal: true

module SifenRb
  # XML del evento de inutilización de un rango de números (manual técnico v150 §11.1.3): timbrado,
  # establecimiento, punto de expedición, rango, tipo de documento y motivo. Sigue Evento_v150.xsd
  # (trGeVeInu).
  module InvalidationXml
    module_function

    # +invalidation+: SifenRb::Invalidation.
    def build(invalidation:, establishment:, expedition_point:, signed_at:)
      EventXml.build(event_id: invalidation.event_id, signed_at: signed_at) do |xml|
        xml.rGeVeInu do
          xml.dNumTim invalidation.timbrado_number
          xml.dEst establishment
          xml.dPunExp expedition_point
          xml.dNumIn Cdc.document_number(invalidation.number_from)
          xml.dNumFin Cdc.document_number(invalidation.number_to)
          xml.iTiDE invalidation.document_type
          xml.mOtEve invalidation.reason
          xml.dSerieNum invalidation.series if Util.presence(invalidation.series)
        end
      end
    end
  end
end

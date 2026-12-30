# frozen_string_literal: true

require "nokogiri"

module SifenRb
  # XML del evento de inutilización de un rango de números (manual técnico v150 §11.1.3): <gGroupGesEve>
  # con un <rEve> que lleva timbrado, establecimiento, punto de expedición, rango, tipo de documento
  # y motivo; todavía sin <Signature> (la agrega el Signer). Sigue Evento_v150.xsd (trGeVeInu).
  class InvalidationXml
    VERSION = "150"
    TIME_FORMAT = "%Y-%m-%dT%H:%M:%S"
    NUMBER_WIDTH = 7

    def self.build(invalidation:, establishment:, expedition_point:, signed_at:) = new(invalidation, establishment, expedition_point, signed_at).to_xml

    def initialize(invalidation, establishment, expedition_point, signed_at)
      @invalidation = invalidation
      @establishment = establishment
      @expedition_point = expedition_point
      @signed_at = signed_at
    end

    def to_xml
      i = @invalidation
      Nokogiri::XML::Builder.new(encoding: "UTF-8") { |xml|
        xml.gGroupGesEve("xmlns" => XML_NAMESPACE) do
          xml.rGesEve do
            xml.rEve("Id" => i.event_id.to_s) do
              xml.dFecFirma SifenRb.local(@signed_at).strftime(TIME_FORMAT)
              xml.dVerFor VERSION
              xml.gGroupTiEvt do
                xml.rGeVeInu do
                  xml.dNumTim i.timbrado_number
                  xml.dEst @establishment
                  xml.dPunExp @expedition_point
                  xml.dNumIn i.number_from.to_s.rjust(NUMBER_WIDTH, "0")
                  xml.dNumFin i.number_to.to_s.rjust(NUMBER_WIDTH, "0")
                  xml.iTiDE i.document_type
                  xml.mOtEve i.reason
                  xml.dSerieNum i.series if Util.presence(i.series)
                end
              end
            end
          end
        end
      }.to_xml(save_with: Nokogiri::XML::Node::SaveOptions::AS_XML)
    end
  end
end

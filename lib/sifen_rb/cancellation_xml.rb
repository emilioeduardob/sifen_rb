# frozen_string_literal: true

require "nokogiri"

module SifenRb
  # XML del evento de cancelación de un DE (manual técnico v150 §11.1.2): <gGroupGesEve> con un
  # <rEve> que lleva el CDC y el motivo, todavía sin <Signature> (la agrega el Signer). El Id del
  # <rEve> es el número del evento (1 a 9999999999). Sigue Evento_v150.xsd.
  class CancellationXml
    VERSION = "150"
    TIME_FORMAT = "%Y-%m-%dT%H:%M:%S"

    def self.build(event_id:, cdc:, reason:, signed_at:) = new(event_id, cdc, reason, signed_at).to_xml

    def initialize(event_id, cdc, reason, signed_at)
      @event_id = event_id
      @cdc = cdc
      @reason = reason
      @signed_at = signed_at
    end

    def to_xml
      Nokogiri::XML::Builder.new(encoding: "UTF-8") { |xml|
        xml.gGroupGesEve("xmlns" => XML_NAMESPACE) do
          xml.rGesEve do
            xml.rEve("Id" => @event_id.to_s) do
              xml.dFecFirma SifenRb.local(@signed_at).strftime(TIME_FORMAT)
              xml.dVerFor VERSION
              xml.gGroupTiEvt do
                xml.rGeVeCan do
                  xml.Id @cdc
                  xml.mOtEve @reason
                end
              end
            end
          end
        end
      }.to_xml(save_with: Nokogiri::XML::Node::SaveOptions::AS_XML)
    end
  end
end

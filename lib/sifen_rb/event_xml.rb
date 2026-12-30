# frozen_string_literal: true

require "nokogiri"

module SifenRb
  # Sobre común de los eventos (manual técnico v150 §11): <gGroupGesEve> con un <rEve> todavía sin
  # <Signature> (la agrega el Signer). El bloque escribe el contenido de <gGroupTiEvt>.
  module EventXml
    VERSION = "150"
    TIME_FORMAT = "%Y-%m-%dT%H:%M:%S"

    module_function

    def build(event_id:, signed_at:)
      builder = Nokogiri::XML::Builder.new(encoding: "UTF-8") do |xml|
        xml.gGroupGesEve("xmlns" => XML_NAMESPACE) do
          xml.rGesEve do
            xml.rEve("Id" => event_id.to_s) do
              xml.dFecFirma SifenRb.local(signed_at).strftime(TIME_FORMAT)
              xml.dVerFor VERSION
              xml.gGroupTiEvt { yield xml }
            end
          end
        end
      end
      Util.to_xml(builder)
    end
  end
end

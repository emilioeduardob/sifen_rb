# frozen_string_literal: true

require "nokogiri"

module SifenRb
  module Export
    # Países admitidos por SIFEN (código ISO alpha-3 => nombre), leídos del XSD oficial.
    module Countries
      XSD = File.join(XSD_DIR, "Paises_v100.xsd")
      LOCAL = "PRY"

      def self.all
        @all ||= Nokogiri::XML(File.read(XSD)).remove_namespaces!.xpath("//simpleType[@name='paisType']//enumeration")
                                        .to_h { |node| [ node["value"], Util.squish(node.at_xpath(".//documentation").text) ] }
                                        .sort_by { |_code, name| name.unicode_normalize(:nfd).gsub(/\p{Mn}/, "") }.to_h.freeze
      end

      def self.name_of(code) = all[code.to_s]

      # Destinos posibles de una exportación: cualquiera menos Paraguay.
      def self.foreign = all.except(LOCAL)
    end
  end
end

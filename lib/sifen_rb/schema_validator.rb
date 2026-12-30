# frozen_string_literal: true

require "nokogiri"

module SifenRb
  # Valida el XML de un DE contra los XSD oficiales v150 (copia local en lib/sifen_rb/xsd).
  class SchemaValidator
    SCHEMA_PATH = File.join(XSD_DIR, "siRecepDE_v150.xsd")
    EVENT_SCHEMA_PATH = File.join(XSD_DIR, "siRecepEvento_v150.xsd")
    # Mensajes de la consulta de RUC (rEnviConsRUC / rResEnviConsRUC); la DNIT no publica versión v150.
    RUC_QUERY_SCHEMA_PATH = File.join(XSD_DIR, "WS_SiConsRUC_v141.xsd")

    # Devuelve la lista de mensajes de error (vacía = válido). Por defecto valida un <rDE>;
    # con `schema_path: EVENT_SCHEMA_PATH`, un <gGroupGesEve>.
    def self.errors(xml, schema_path: SCHEMA_PATH)
      new(schema_path).errors(xml)
    end

    def initialize(schema_path = SCHEMA_PATH)
      @schema_path = schema_path
    end

    def errors(xml)
      document = Nokogiri::XML(xml) { |config| config.strict }
      schema.validate(document).map(&:message)
    rescue Nokogiri::XML::SyntaxError => e
      [ e.message ]
    end

    def valid?(xml) = errors(xml).empty?

    private

    def schema
      # Con un File, Nokogiri usa su ruta como base para resolver los include/import relativos.
      @schema ||= File.open(@schema_path) { |file| Nokogiri::XML::Schema(file) }
    end
  end
end

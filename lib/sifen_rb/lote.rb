# frozen_string_literal: true

module SifenRb
  class Lote
    attr_reader :documents, :configuration

    def initialize(documents:, configuration:)
      @documents = Array(documents)
      @configuration = configuration
    end

    # Batch payload: concatenation of signed rDE XML documents (SET may expect SOAP; adjust when integrating).
    def to_xml_body
      csc_key = configuration.csc_key
      parts = documents.map do |doc|
        unsigned = XmlBuilder.new(doc, csc_key: csc_key).unsigned_rde_xml
        cdc = doc.build_cdc(csc_key: csc_key)
        Signer.new(configuration).sign(unsigned, cdc: cdc, qr_options: { ruc: configuration.ruc })
      end
      parts.join("\n")
    end
  end
end

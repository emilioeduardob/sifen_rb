# frozen_string_literal: true

require "nokogiri"
require "base64"
require "openssl"

module SifenRb
  # Verifica la firma XMLDSig de un DE (o de un evento) como lo haría SIFEN: recalcula el DigestValue del DE
  # (exc-c14n) y valida el SignatureValue del SignedInfo (c14n inclusivo) con el certificado
  # que viene en el propio XML. Se usa como autocontrol después de firmar y en el transporte
  # simulado. No valida la cadena del certificado (eso lo hace SIFEN con la LCR).
  class SignatureVerifier
    DS = { "ds" => Signer::DSIG }.freeze

    def self.errors(xml) = new(xml).errors
    def self.valid?(xml) = errors(xml).empty?

    def initialize(xml)
      # Los eventos llevan el schemaLocation agregado después de firmar (ver Signer).
      @xml = xml.include?("<gGroupGesEve") ? strip_schema_attributes(xml) : xml
    end

    def errors
      document = Nokogiri::XML(@xml)
      signed = Signer.signable_node(document)
      signature = signed&.next_element
      return [ "No hay un nodo firmado (<DE> o <rEve>) seguido de <Signature>" ] unless signed && signature&.name == "Signature"

      list = []
      list << "La Reference no apunta al Id del nodo firmado" unless signature.at_xpath("ds:SignedInfo/ds:Reference/@URI", DS)&.value == "##{signed['Id']}"
      list << "El DigestValue no coincide con el nodo firmado" unless digest_matches?(signed, signature)
      list << "El SignatureValue no verifica con el certificado" unless signature_valid?(signature)
      list
    rescue StandardError => e
      [ "No se pudo verificar la firma: #{e.message}" ]
    end

    private

    def strip_schema_attributes(xml)
      Signer::EVENT_SCHEMA_ATTRIBUTES.keys.reduce(xml) { |text, name| text.sub(/ #{name}="[^"]*"/, "") }
    end

    def digest_matches?(signed, signature)
      Signer.digest(signed) == signature.at_xpath("ds:SignedInfo/ds:Reference/ds:DigestValue", DS)&.text.to_s.strip
    end

    def signature_valid?(signature)
      certificate = OpenSSL::X509::Certificate.new(Base64.decode64(signature.at_xpath("ds:KeyInfo/ds:X509Data/ds:X509Certificate", DS).text))
      value = Base64.decode64(signature.at_xpath("ds:SignatureValue", DS).text)
      signed_info = signature.at_xpath("ds:SignedInfo", DS).canonicalize(Nokogiri::XML::XML_C14N_1_0)
      certificate.public_key.verify(OpenSSL::Digest.new("SHA256"), value, signed_info)
    end
  end
end

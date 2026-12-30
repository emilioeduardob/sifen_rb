# frozen_string_literal: true

require "nokogiri"
require "base64"
require "openssl"

module SifenRb
  # Firma un DE con XMLDSig enveloped (manual técnico v150 §7.6 y NT 16): RSA-SHA256,
  # Reference al atributo Id del DE (el CDC) con transforms enveloped-signature +
  # exc-c14n, CanonicalizationMethod c14n inclusivo, y KeyInfo con solo el X509Certificate.
  #
  # La <Signature> va como hermana de <DE> dentro de <rDE>, por eso la gema xmldsig no
  # sirve: su transform enveloped asume la firma dentro del nodo referenciado. Aquí se
  # implementa directamente, y los specs verifican el resultado con OpenSSL.
  #
  # Recibe el XML de <rDE> con <dVerFor> y <DE Id="CDC">, todavía sin <Signature> ni
  # <gCamFuFD> (el QR necesita el DigestValue de esta firma, así que se agrega después).
  #
  # También firma un evento (<gGroupGesEve>): la <Signature> va como hermana de <rEve Id="n">
  # dentro de <rGesEve>, con la Reference al Id numérico del evento.
  class Signer
    class Error < SifenRb::Error; end

    DSIG = "http://www.w3.org/2000/09/xmldsig#"
    CANONICALIZATION = "http://www.w3.org/TR/2001/REC-xml-c14n-20010315"
    EXC_C14N = "http://www.w3.org/2001/10/xml-exc-c14n#"
    # Nodo que se firma: el <DE> de un documento o el <rEve> de un evento. La <Signature> va a continuación.
    DE_PATH = "/xmlns:rDE/xmlns:DE"
    EVENT_PATH = "/xmlns:gGroupGesEve/xmlns:rGesEve/xmlns:rEve"
    EVENT_ID_FORMAT = /\A[1-9]\d{0,9}\z/
    # SIFEN exige el schemaLocation en la raíz del evento pero calcula la firma sin él: se agrega
    # después de firmar (antes da "0141") y SignatureVerifier lo quita antes de verificar.
    EVENT_SCHEMA_ATTRIBUTES = {
      "xmlns:xsi" => "http://www.w3.org/2001/XMLSchema-instance",
      "xsi:schemaLocation" => "#{XML_NAMESPACE} siRecepEvento_v150.xsd"
    }.freeze
    SIGNATURE_METHOD = "http://www.w3.org/2001/04/xmldsig-more#rsa-sha256"
    DIGEST_METHOD = "http://www.w3.org/2001/04/xmlenc#sha256"

    Signed = Struct.new(:xml, :digest_value, keyword_init: true)

    # DigestValue de un nodo firmado (exc-c14n + SHA-256). Lo usan la firma y su verificación.
    def self.digest(node)
      Base64.strict_encode64(OpenSSL::Digest::SHA256.digest(node.canonicalize(Nokogiri::XML::XML_C14N_EXCLUSIVE_1_0)))
    end

    # El <DE> o el <rEve> que se firma, o nil.
    def self.signable_node(document)
      ns = { xmlns: XML_NAMESPACE }
      document.at_xpath(DE_PATH, ns) || document.at_xpath(EVENT_PATH, ns)
    end

    def self.for(credentials)
      new(private_key: credentials.private_key, certificate: credentials.certificate)
    end

    def initialize(private_key:, certificate:)
      @private_key = private_key
      @certificate = certificate
    end

    def sign(xml)
      document = parse(xml)
      node = self.class.signable_node(document) || raise(Error, "El XML no tiene <rDE><DE> ni <gGroupGesEve><rGesEve><rEve>")
      reference = node["Id"]
      validate_reference!(node, reference)
      raise Error, "El documento ya está firmado" if document.at_xpath("//ds:Signature", ds: DSIG)

      signature = node.add_next_sibling(signature_skeleton(reference)).first
      digest_value = self.class.digest(node)
      signature.at_xpath("ds:SignedInfo/ds:Reference/ds:DigestValue", ds: DSIG).content = digest_value

      signed_info = signature.at_xpath("ds:SignedInfo", ds: DSIG)
      raw_signature = @private_key.sign(OpenSSL::Digest.new("SHA256"), signed_info.canonicalize(Nokogiri::XML::XML_C14N_1_0))
      signature.at_xpath("ds:SignatureValue", ds: DSIG).content = Base64.strict_encode64(raw_signature)

      xml = Util.to_xml(document)
      xml = declare_event_schema(xml) if node.name == "rEve"
      Signed.new(xml: xml, digest_value: digest_value)
    end

    private

    def declare_event_schema(xml)
      attributes = EVENT_SCHEMA_ATTRIBUTES.map { |name, value| "#{name}=\"#{value}\"" }.join(" ")
      xml.sub("<gGroupGesEve ", "<gGroupGesEve #{attributes} ")
    end

    def validate_reference!(node, reference)
      if node.name == "rEve"
        raise Error, "El Id del evento no es válido" unless EVENT_ID_FORMAT.match?(reference.to_s)
      else
        raise Error, "El CDC (atributo Id del DE) no es válido" unless Cdc.valid?(reference)
      end
    end

    def parse(xml)
      Nokogiri::XML(xml, nil, "UTF-8", Nokogiri::XML::ParseOptions::STRICT)
    rescue Nokogiri::XML::SyntaxError => e
      raise Error, "El XML no está bien formado: #{e.message}"
    end

    def signature_skeleton(reference)
      <<~XML.delete("\n")
        <Signature xmlns="#{DSIG}"><SignedInfo>
        <CanonicalizationMethod Algorithm="#{CANONICALIZATION}"/>
        <SignatureMethod Algorithm="#{SIGNATURE_METHOD}"/>
        <Reference URI="##{reference}"><Transforms>
        <Transform Algorithm="#{DSIG}enveloped-signature"/>
        <Transform Algorithm="#{EXC_C14N}"/>
        </Transforms>
        <DigestMethod Algorithm="#{DIGEST_METHOD}"/>
        <DigestValue></DigestValue></Reference></SignedInfo>
        <SignatureValue></SignatureValue>
        <KeyInfo><X509Data><X509Certificate>#{Base64.strict_encode64(@certificate.to_der)}</X509Certificate></X509Data></KeyInfo>
        </Signature>
      XML
    end
  end
end

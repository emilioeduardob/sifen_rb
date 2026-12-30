# frozen_string_literal: true

require "openssl"
require "base64"
require "nokogiri"

module SifenRb
  class Signer
    DS_NS = "http://www.w3.org/2000/09/xmldsig#"
    EXC_C14N = "http://www.w3.org/2001/10/xml-exc-c14n#"
    RSA_SHA256 = "http://www.w3.org/2001/04/xmldsig-more#rsa-sha256"
    SHA256 = "http://www.w3.org/2001/04/xmlenc#sha256"

    def initialize(configuration)
      @configuration = configuration
      @configuration.validate_for_signing!
    end

    # The QR is built from the XML itself; cdc and qr_options are still accepted so
    # callers keep working.
    def sign(unsigned_rde_xml, cdc: nil, qr_options: {})
      @configuration.validate_for_qr!
      doc = Nokogiri::XML(unsigned_rde_xml, &:noblanks)
      de = doc.at_xpath("//*[local-name()='DE']")
      raise(SigningError, "DE element not found") unless de

      id = de["Id"]
      raise(SigningError, "DE/@Id missing") if id.nil? || id.empty?

      key = load_private_key
      cert = load_certificate

      canon_de = de.canonicalize(Nokogiri::XML::XML_C14N_EXCLUSIVE_1_0)
      digest_val = Base64.strict_encode64(OpenSSL::Digest::SHA256.digest(canon_de))

      sig_doc = build_signature_template(id, digest_val)
      si = sig_doc.at_xpath("//ds:SignedInfo", "ds" => DS_NS)
      si_canon = si.canonicalize(Nokogiri::XML::XML_C14N_EXCLUSIVE_1_0)
      sig_bin = key.sign(OpenSSL::Digest::SHA256.new, si_canon)
      sig_value = Base64.strict_encode64(sig_bin)
      cert_b64 = Base64.strict_encode64(cert.to_der)

      sig_root = sig_doc.at_xpath("//ds:Signature", "ds" => DS_NS)
      Nokogiri::XML::Builder.with(sig_root) do |xml|
        xml["ds"].SignatureValue sig_value
        xml["ds"].KeyInfo do
          xml["ds"].X509Data do
            xml["ds"].X509Certificate cert_b64
          end
        end
      end

      sig_xml = sig_doc.root.to_xml(save_with: Nokogiri::XML::Node::SaveOptions::AS_XML)
      sig_xml = sig_xml.sub(%r{\A<\?xml[^>]*>\s*}i, "")

      qr = qr_url(doc, id, digest_val)

      gcam_xml = +"<gCamFuFD xmlns=\"#{XmlBuilder::NS}\"><dCarQR>"
      gcam_xml << escape_xml_text(qr)
      gcam_xml << "</dCarQR></gCamFuFD>"

      idx = unsigned_rde_xml.rindex("</rDE>")
      raise(SigningError, "cannot locate closing rDE") unless idx

      unsigned_rde_xml[0...idx] + sig_xml + gcam_xml + "</rDE>"
    end

    private

    def qr_url(doc, cdc, digest_val)
      value = ->(tag) { doc.at_xpath("//*[local-name()='#{tag}']")&.text }
      ruc = value.call("dRucRec")

      QrBuilder.build(
        environment: @configuration.environment,
        cdc: cdc,
        issued_at: value.call("dFeEmiDE"),
        receptor_key: ruc ? :dRucRec : :dNumIDRec,
        receptor_id: ruc || value.call("dNumIDRec"),
        total: value.call("dTotGralOpe"),
        total_iva: value.call("dTotIVA"),
        items_count: doc.xpath("//*[local-name()='gCamItem']").size,
        digest_value: digest_val,
        csc_id: @configuration.csc,
        csc: @configuration.csc_key
      )
    end

    def escape_xml_text(s)
      s.to_s.gsub("&", "&amp;").gsub("<", "&lt;").gsub(">", "&gt;")
    end

    def build_signature_template(id, digest_val)
      builder = Nokogiri::XML::Builder.new do |xml|
        xml["ds"].Signature("xmlns:ds" => DS_NS) do
          xml["ds"].SignedInfo do
            xml["ds"].CanonicalizationMethod("Algorithm" => EXC_C14N)
            xml["ds"].SignatureMethod("Algorithm" => RSA_SHA256)
            xml["ds"].Reference("URI" => "##{id}") do
              xml["ds"].Transforms do
                xml["ds"].Transform("Algorithm" => EXC_C14N)
              end
              xml["ds"].DigestMethod("Algorithm" => SHA256)
              xml["ds"].DigestValue digest_val
            end
          end
        end
      end
      builder.doc
    end

    def load_private_key
      pem = read_pem(@configuration.private_key_path, @configuration.private_key_pem)
      OpenSSL::PKey::RSA.new(pem)
    rescue OpenSSL::PKey::RSAError => e
      raise(SigningError, e.message)
    end

    def load_certificate
      pem = read_pem(@configuration.certificate_path, @configuration.certificate_pem)
      OpenSSL::X509::Certificate.new(pem)
    rescue OpenSSL::X509::CertificateError => e
      raise(SigningError, e.message)
    end

    def read_pem(path, inline)
      return inline if inline && !inline.empty?

      raise(SigningError, "certificate/key path or PEM missing") if path.nil? || path.empty?

      File.read(path)
    end
  end
end

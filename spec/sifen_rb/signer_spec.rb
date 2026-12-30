require "spec_helper"

RSpec.describe SifenRb::Signer do
  let(:p12) { SifenRb::Certificate.open(build_p12, "secret") }
  let(:signer) { described_class.new(private_key: p12.private_key, certificate: p12.certificate) }
  let(:cdc) { sample_cdc }
  let(:signed) { signer.sign(sample_unsigned_de_xml(cdc: cdc)) }
  let(:ds) { { "ds" => "http://www.w3.org/2000/09/xmldsig#", "s" => SifenRb::XML_NAMESPACE } }

  # Verificación independiente del firmador: se vuelve a parsear el XML serializado y se
  # recalcula todo con OpenSSL, como lo haría SIFEN.
  def verify(xml)
    doc = Nokogiri::XML(xml)
    de = doc.at_xpath("/s:rDE/s:DE", ds)
    signature = doc.at_xpath("/s:rDE/ds:Signature", ds)
    digest = Base64.strict_encode64(OpenSSL::Digest::SHA256.digest(de.canonicalize(Nokogiri::XML::XML_C14N_EXCLUSIVE_1_0)))
    signed_info = signature.at_xpath("ds:SignedInfo", ds).canonicalize(Nokogiri::XML::XML_C14N_1_0)
    value = Base64.strict_decode64(signature.at_xpath("ds:SignatureValue", ds).text)

    {
      digest_ok: digest == signature.at_xpath("ds:SignedInfo/ds:Reference/ds:DigestValue", ds).text,
      signature_ok: p12.certificate.public_key.verify(OpenSSL::Digest.new("SHA256"), value, signed_info)
    }
  end

  it "firma el DE y la firma verifica" do
    expect(verify(signed.xml)).to eq(digest_ok: true, signature_ok: true)
  end

  it "deja la Signature como hermana del DE, justo después" do
    doc = Nokogiri::XML(signed.xml)

    expect(doc.root.element_children.map(&:name)).to eq(%w[dVerFor DE Signature])
  end

  it "referencia el CDC y usa los algoritmos del manual" do
    doc = Nokogiri::XML(signed.xml)

    expect(doc.at_xpath("//ds:Reference/@URI", ds).value).to eq("##{cdc}")
    expect(doc.at_xpath("//ds:SignatureMethod/@Algorithm", ds).value).to eq("http://www.w3.org/2001/04/xmldsig-more#rsa-sha256")
    expect(doc.at_xpath("//ds:DigestMethod/@Algorithm", ds).value).to eq("http://www.w3.org/2001/04/xmlenc#sha256")
    expect(doc.xpath("//ds:Transform/@Algorithm", ds).map(&:value)).to eq(
      %w[http://www.w3.org/2000/09/xmldsig#enveloped-signature http://www.w3.org/2001/10/xml-exc-c14n#]
    )
  end

  it "incluye solo el certificado en KeyInfo (sin X509SubjectName, IssuerSerial, etc.)" do
    key_info = Nokogiri::XML(signed.xml).at_xpath("//ds:KeyInfo", ds)

    expect(key_info.xpath(".//*").map(&:name)).to eq(%w[X509Data X509Certificate])
    expect(Base64.strict_decode64(key_info.at_xpath(".//ds:X509Certificate", ds).text)).to eq(p12.certificate.to_der)
  end

  it "devuelve el DigestValue para el QR" do
    expect(signed.digest_value).to eq(Nokogiri::XML(signed.xml).at_xpath("//ds:DigestValue", ds).text)
    expect(Base64.strict_decode64(signed.digest_value).bytesize).to eq(32)
  end

  it "la firma falla si se altera el DE después de firmar" do
    tampered = signed.xml.sub("PRODUCTO DE PRUEBA", "OTRO PRODUCTO")

    expect(verify(tampered)).to include(digest_ok: false)
  end

  it "mantiene el documento válido contra los XSD" do
    qr = SifenRb::Qr.url(environment: "test", cdc: cdc, issued_at: Time.utc(2026, 10, 22, 10), total: 110_000, vat_total: 10_000,
                       items_count: 1, digest_value: signed.digest_value, csc_id: "0001", csc: "A" * 32)

    expect(SifenRb::SchemaValidator.errors(with_qr_group(signed.xml, qr_url: qr))).to eq([])
  end

  it "rechaza un XML sin DE, con CDC inválido o ya firmado" do
    expect { signer.sign("<rDE xmlns=\"#{SifenRb::XML_NAMESPACE}\"/>") }.to raise_error(described_class::Error, /<rDE><DE>/)
    expect { signer.sign(sample_unsigned_de_xml(cdc: cdc[0, 43] + "9")) }.to raise_error(described_class::Error, /CDC/)
    expect { signer.sign(signed.xml) }.to raise_error(described_class::Error, /ya está firmado/)
  end

  it "informa un XML mal formado con su propio error" do
    expect { signer.sign("<rDE>") }.to raise_error(described_class::Error, /bien formado/)
  end

  it "firma con las credenciales del emisor" do
    credentials = SifenRb::Credentials.new(p12: build_p12, password: "secret")

    expect(described_class.for(credentials).sign(sample_unsigned_de_xml).xml).to include("<SignatureValue>")
  end

  describe "un evento" do
    let(:event_xml) { SifenRb::CancellationXml.build(event_id: 7, cdc: cdc, reason: "Error de carga", signed_at: Time.now) }
    let(:event_schema) { SifenRb::SchemaValidator::EVENT_SCHEMA_PATH }

    it "firma el <rEve> y la firma verifica, con el Id numérico como Reference" do
      xml = signer.sign(event_xml).xml

      expect(SifenRb::SignatureVerifier.errors(xml)).to be_empty
      expect(Nokogiri::XML(xml).at_xpath("//ds:Reference/@URI", ds).value).to eq("#7")
      expect(SifenRb::SchemaValidator.errors(xml, schema_path: event_schema)).to be_empty
    end

    # Verificado contra SIFEN de pruebas: sin schemaLocation responde "0160 XML mal formado", y si se
    # agrega antes de firmar responde "0141" (la firma no coincide).
    it "declara el schemaLocation después de firmar, fuera de lo firmado" do
      xml = signer.sign(event_xml).xml
      document = Nokogiri::XML(xml)

      expect(document.root["xsi:schemaLocation"] || document.root["schemaLocation"])
        .to eq("#{SifenRb::XML_NAMESPACE} siRecepEvento_v150.xsd")

      plain = Nokogiri::XML(xml.sub(/ xmlns:xsi="[^"]*"/, "").sub(/ xsi:schemaLocation="[^"]*"/, ""))
      signed_info = plain.at_xpath("//ds:SignedInfo", ds).canonicalize(Nokogiri::XML::XML_C14N_1_0)
      value = Base64.decode64(plain.at_xpath("//ds:SignatureValue", ds).text)
      expect(p12.certificate.public_key.verify(OpenSSL::Digest.new("SHA256"), value, signed_info)).to be(true)
    end

    it "deja la Signature como hermana del <rEve>, dentro de <rGesEve>" do
      signature = Nokogiri::XML(signer.sign(event_xml).xml).at_xpath("//s:rEve/following-sibling::*[1]", ds)

      expect(signature.name).to eq("Signature")
      expect(signature.parent.name).to eq("rGesEve")
    end

    it "rechaza un Id de evento que no es un número de hasta 10 dígitos" do
      [ "0", "abc", "12345678901" ].each do |id|
        xml = event_xml.sub('Id="7"', %(Id="#{id}"))
        expect { signer.sign(xml) }.to raise_error(described_class::Error, /Id del evento/)
      end
    end

    it "no vuelve a firmar un evento ya firmado" do
      expect { signer.sign(signer.sign(event_xml).xml) }.to raise_error(described_class::Error, /ya está firmado/)
    end
  end
end

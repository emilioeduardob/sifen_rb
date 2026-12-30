require "spec_helper"

RSpec.describe SifenRb::SignatureVerifier do
  let(:p12) { SifenRb::Certificate.open(build_p12, "secret") }
  let(:signed) { SifenRb::Signer.new(private_key: p12.private_key, certificate: p12.certificate).sign(sample_unsigned_de_xml).xml }

  it "acepta un DE recién firmado" do
    expect(described_class.errors(signed)).to eq([])
    expect(described_class.valid?(signed)).to be(true)
  end

  it "detecta un DE alterado después de firmar" do
    errors = described_class.errors(signed.sub("PRODUCTO DE PRUEBA", "OTRO PRODUCTO"))

    expect(errors.join).to include("DigestValue")
  end

  it "detecta un SignedInfo alterado" do
    errors = described_class.errors(signed.sub("<DigestValue>", "<DigestValue>AAAA"))

    expect(errors).not_to be_empty
  end

  it "detecta una firma de otra clave" do
    other_key = OpenSSL::PKey::RSA.new(2048)
    doc = Nokogiri::XML(signed)
    ns = { "ds" => "http://www.w3.org/2000/09/xmldsig#" }
    signed_info = doc.at_xpath("//ds:SignedInfo", ns).canonicalize(Nokogiri::XML::XML_C14N_1_0)
    doc.at_xpath("//ds:SignatureValue", ns).content = Base64.strict_encode64(other_key.sign(OpenSSL::Digest.new("SHA256"), signed_info))

    expect(described_class.errors(doc.to_xml).join).to include("SignatureValue")
  end

  it "rechaza un documento sin firma o con una Reference que no apunta al CDC" do
    expect(described_class.errors(sample_unsigned_de_xml).join).to include("Signature")
    expect(described_class.errors(signed.sub(/URI="#\d+"/, 'URI="#1234"')).join).to include("Reference")
  end

  it "informa un XML ilegible sin lanzar" do
    expect(described_class.errors("<rDE>")).not_to be_empty
  end
end

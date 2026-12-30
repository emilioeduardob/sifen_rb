require "spec_helper"

RSpec.describe SifenRb::SchemaValidator do
  let(:p12) { SifenRb::Certificate.open(build_p12, "secret") }
  let(:signed) { SifenRb::Signer.new(private_key: p12.private_key, certificate: p12.certificate).sign(sample_unsigned_de_xml) }
  let(:qr_url) do
    SifenRb::Qr.url(environment: "test", cdc: sample_cdc, issued_at: Time.utc(2026, 10, 22, 10, 0, 0), total: 110_000, vat_total: 10_000,
                  items_count: 1, digest_value: signed.digest_value, csc_id: "0001", csc: "ABCD0000000000000000000000000000",
                  receiver: { ruc: "88899990" })
  end

  it "acepta el XML de ejemplo (con firma y QR) contra los XSD oficiales v150" do
    expect(described_class.errors(with_qr_group(signed.xml, qr_url: qr_url))).to eq([])
  end

  it "rechaza un documento incompleto y explica por qué" do
    xml = sample_unsigned_de_xml.sub(%r{<dNumCas>.*?</dNumCas>}, "")

    expect(described_class.errors(xml).join).to include("dNumCas")
  end

  it "informa un XML mal formado sin lanzar" do
    expect(described_class.errors("<rDE>")).not_to be_empty
  end
end

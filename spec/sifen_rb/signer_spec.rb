# frozen_string_literal: true

require "spec_helper"
require "support/ssl_fixtures"
require "date"

RSpec.describe SifenRb::Signer do
  let(:ssl_pair) { SslFixtures.key_and_cert_pem }
  let(:key_pem) { ssl_pair[0] }
  let(:cert_pem) { ssl_pair[1] }

  let(:config) do
    SifenRb::Configuration.new(
      ruc: "8012345-6",
      csc: "0001",
      csc_key: "ABCDEFGH12345678",
      certificate_pem: cert_pem,
      private_key_pem: key_pem
    )
  end

  let(:factura) do
    SifenRb::Document::Factura.new(
      timbrado_number: "12345678",
      timbrado_start_date: Date.new(2024, 1, 1),
      establishment: "001",
      expedition_point: "001",
      document_number: "0000047",
      issue_date: Date.new(2024, 1, 15),
      currency: "PYG",
      emisor: {
        ruc: "8012345-6",
        razon_social: "Test SA",
        address: "Addr",
        phone: "021123456",
        email: "a@b.com",
        departamento: 1,
        departamento_descripcion: "CAPITAL",
        ciudad: 1,
        ciudad_descripcion: "ASUNCION (DISTRITO)",
        tipo_contribuyente: 2,
        tipo_regimen: 8
      },
      receptor: {
        tipo_operacion: 1,
        ruc_or_ci: "1234567-8",
        razon_social: "Cliente",
        address: "X",
        email: "c@d.com",
        pais: "PRY"
      },
      items: [
        { description: "P", quantity: 1, unit: "UNI", unit_price: 1000, iva_rate: 10, tax_type: :included }
      ],
      condicion_pago: :contado,
      payment_method: :efectivo,
      security_code: "123456789"
    )
  end

  it "signs XML that parses with Nokogiri and contains ds:Signature" do
    unsigned = SifenRb::XmlBuilder.new(factura, csc_key: config.csc_key).unsigned_rde_xml
    cdc = factura.build_cdc(csc_key: config.csc_key)
    signed = described_class.new(config).sign(unsigned, cdc: cdc)

    doc = Nokogiri::XML(signed)
    expect(doc.at_xpath("//*[local-name()='Signature']")).not_to be_nil
    expect(doc.at_xpath("//*[local-name()='SignatureValue']")&.text.to_s.strip).not_to be_empty
  end

  it "puts in the QR the values of the signed XML" do
    unsigned = SifenRb::XmlBuilder.new(factura, csc_key: config.csc_key).unsigned_rde_xml
    doc = Nokogiri::XML(described_class.new(config).sign(unsigned))
    text = ->(tag) { doc.at_xpath("//*[local-name()='#{tag}']").text }
    params = URI.decode_www_form(URI(text.call("dCarQR")).query).to_h

    expect(params).to include("Id" => factura.build_cdc, "dRucRec" => "1234567",
                              "dTotGralOpe" => "1000", "cItems" => "1", "IdCSC" => "0001")
    expect([params["dFeEmiDE"]].pack("H*")).to eq(text.call("dFeEmiDE"))
    expect([params["DigestValue"]].pack("H*")).to eq(text.call("DigestValue"))
  end

  it "accepts PEM strings for certificate and key" do
    unsigned = SifenRb::XmlBuilder.new(factura, csc_key: config.csc_key).unsigned_rde_xml
    cdc = factura.build_cdc(csc_key: config.csc_key)
    expect { described_class.new(config).sign(unsigned, cdc: cdc) }.not_to raise_error
  end
end

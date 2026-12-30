require "spec_helper"

RSpec.describe SifenRb::Emitter do
  let(:setting) { sifen_setting }
  let(:emitter) { described_class.new(setting) }
  let(:ds) { { "ds" => "http://www.w3.org/2000/09/xmldsig#", "s" => SifenRb::XML_NAMESPACE } }

  def xml(issued) = Nokogiri::XML(issued.xml_signed)
  def text(issued, path) = xml(issued).at_xpath(path, ds)&.text

  it "emite una factura firmada, con QR y válida contra los XSD" do
    issued = emitter.issue(sifen_document)

    expect(SifenRb::Cdc.valid?(issued.cdc)).to be(true)
    expect(SifenRb::SchemaValidator.errors(issued.xml_signed)).to eq([])
    expect(SifenRb::SignatureVerifier.errors(issued.xml_signed)).to eq([])
    expect(xml(issued).root.element_children.map(&:name)).to eq(%w[dVerFor DE Signature gCamFuFD])
    expect(text(issued, "//s:dCarQR")).to eq(issued.qr_url)
    expect(issued.qr_url).not_to include(setting.csc)
    expect(text(issued, "//s:dFeEmiDE")).to eq("2026-10-22T10:00:00") # hora de Paraguay (UTC-3)
    expect(text(issued, "//s:dTelEmi")).to eq("021123456")
  end

  it "conserva el CDC al volver a generar con el mismo código de seguridad" do
    first = emitter.issue(sifen_document)

    expect(emitter.issue(sifen_document, security_code: first.security_code).cdc).to eq(first.cdc)
  end

  it "emite a crédito y reparte los descuentos globales" do
    document = sifen_document(items: [ sifen_item, sifen_item(code: "7002", vat_rate: 5, unit_price: 21_000) ],
                              discounts: [ SifenRb::Discount.new(vat_rate: 10, amount: 10_000) ],
                              condition: SifenRb::Credit.new(term_days: 30))
    issued = emitter.issue(document)

    expect(text(issued, "//s:dPlazoCre")).to eq("30 días")
    expect(text(issued, "//s:dTotGralOpe")).to eq("121000")
    expect(text(issued, "//s:dTotDesc")).to eq("10000")
  end

  it "emite una nota de crédito sobre un documento electrónico o impreso" do
    cdc = emitter.issue(sifen_document).cdc
    electronic = emitter.issue(sifen_credit_note(reference: SifenRb::ElectronicReference.new(cdc: cdc)))
    printed = emitter.issue(sifen_credit_note(reference: SifenRb::PrintedReference.new(
      timbrado_number: "12345678", establishment: "001", expedition_point: "001", number: 7, date: Date.new(2026, 1, 1)
    )))

    expect(electronic.cdc).to start_with("05")
    expect(text(electronic, "//s:dCdCDERef")).to eq(cdc)
    expect(text(printed, "//s:dNumDocAso")).to eq("0000007")
  end

  it "exporta al extranjero con los datos en dInfoFisc" do
    receiver = SifenRb::Receiver.abroad(name: "ACME Importadora", country: "ARG", address: "Av. 1")
    info = SifenRb::Export::Data.info_text("negotiation_terms" => "FOB", "destination_country" => "ARG", "carrier" => "Flota")
    issued = emitter.issue(sifen_document(items: [ sifen_item(vat_rate: 0) ], receiver: receiver, export_info: info))

    expect(text(issued, "//s:iTiOpe")).to eq("4")
    expect(text(issued, "//s:dInfoFisc")).to include("País de Destino: Argentina")
  end

  it "explica en español un XML que no cumple el esquema" do
    expect { emitter.issue(sifen_document(issuer: sifen_issuer(email: "no es un correo"))) }
      .to raise_error(SifenRb::Error, /no cumple el esquema/)
  end

  it "arma los eventos de cancelación e inutilización firmados" do
    cdc = emitter.issue(sifen_document).cdc
    cancellation = emitter.cancellation(event_id: 7, cdc: cdc, reason: "Error de carga")
    range = SifenRb::Invalidation.new(event_id: 5_000_000_001, timbrado_number: "80012345", number_from: 90, number_to: 92,
                                      document_type: 1, reason: "Impresión fallida")
    invalidation = emitter.invalidation(range, establishment: "001", expedition_point: "001")

    [ cancellation, invalidation ].each do |event|
      expect(SifenRb::SignatureVerifier.errors(event.xml_signed)).to eq([])
      expect(SifenRb::SchemaValidator.errors(event.xml_signed, schema_path: SifenRb::SchemaValidator::EVENT_SCHEMA_PATH)).to eq([])
    end
  end
end

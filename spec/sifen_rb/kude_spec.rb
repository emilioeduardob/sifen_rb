require "spec_helper"

RSpec.describe SifenRb::Kude::Ticket do
  let(:document) { sifen_document }
  let(:issued) { issue(document) }
  let(:data) do
    described_class::Data.new(
      header: described_class::Header.new(name: "EMPRESA DE PRUEBA S.A.", full_ruc: "80012345-0"), environment: "test",
      cdc: issued.cdc, qr_url: issued.qr_url, xml: issued.xml_signed, number: "001-001-0000001", receiver: document.receiver,
      lines: document.lines, timbrado: document.timbrado, condition: SifenRb::Cash.new
    )
  end
  let(:ticket) { described_class.new(data) }

  it "arma el ticket con los datos del documento firmado" do
    expect(ticket.to_text).to include("FACTURA ELECTRÓNICA", "CONTADO", "DOCUMENTO DE PRUEBA", "Fecha: 22/10/2026 10:00:00",
                                      "SON GUARANÍES: CIENTO DIEZ MIL")
  end

  it "se convierte a ESC/POS y a PDF" do
    expect(SifenRb::Kude::EscPos.render(ticket)).to start_with("\e@".b)
    expect(SifenRb::Kude::Pdf.render(ticket)).to start_with("%PDF")
  end

  it "no imprime un documento sin firmar" do
    expect { described_class.new(data.with(qr_url: nil)) }.to raise_error(SifenRb::Error, /no está firmado/)
  end
end

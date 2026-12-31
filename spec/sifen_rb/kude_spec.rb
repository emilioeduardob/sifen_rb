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

  it "imprime completa una descripción larga, en varios renglones y con la cantidad en el primero" do
    description = (1..12).map { |n| "COMPONENTE#{n} 100MG" }.join(" + ")
    lines = document.lines
    lines.lines.first.description = description
    long = data.with(lines: lines)

    rows = described_class.new(long).to_text.lines.map(&:rstrip)
    first = rows.index { |row| row.start_with?("COMPONENTE1 ") }

    expect(rows[first]).to end_with(" 1")
    expect(rows.map(&:length).max).to be <= described_class::WIDTH
    expect(rows.join(" ").gsub(/\s+/, " ")).to include("COMPONENTE12 100MG")
  end

  it "se convierte a ESC/POS" do
    expect(SifenRb::Kude::EscPos.render(ticket)).to start_with("\e@".b)
  end

  it "no imprime un documento sin firmar" do
    expect { described_class.new(data.with(qr_url: nil)) }.to raise_error(SifenRb::Error, /no está firmado/)
  end
end

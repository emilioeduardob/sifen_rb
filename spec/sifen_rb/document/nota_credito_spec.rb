# frozen_string_literal: true

require "spec_helper"
require "date"

RSpec.describe SifenRb::Document::NotaCredito do
  let(:emisor) do
    {
      ruc: "8012345-6",
      razon_social: "E",
      address: "A",
      phone: "021",
      email: "a@b.com",
      departamento: 1,
      departamento_descripcion: "CAPITAL",
      ciudad: 1,
      ciudad_descripcion: "ASUNCION (DISTRITO)",
      tipo_contribuyente: 2,
      tipo_regimen: 8
    }
  end

  let(:receptor) do
    {
      tipo_operacion: 1,
      ruc_or_ci: "1234567-8",
      razon_social: "C",
      address: "X",
      pais: "PRY"
    }
  end

  let(:doc) do
    described_class.new(
      motivo_codigo: 1,
      motivo_descripcion: "Devolución",
      timbrado_number: "12345678",
      timbrado_start_date: Date.new(2024, 1, 1),
      establishment: "001",
      expedition_point: "001",
      document_number: "0000001",
      issue_date: Date.new(2024, 2, 1),
      emisor: emisor,
      receptor: receptor,
      items: [
        { description: "X", quantity: 1, unit: "UNI", unit_price: 1000, iva_rate: 10, tax_type: :included }
      ],
      condicion_pago: :contado,
      payment_method: :efectivo,
      security_code: "123456789"
    )
  end

  before do
    SifenRb.configure { |c| c.csc_key = "ABCDEFGH12345678" }
  end

  it "to_xml is valid XML and uses tipo nota crédito (5)" do
    xml = doc.to_xml
    expect { Nokogiri::XML(xml) }.not_to raise_error
    expect(Nokogiri::XML(xml).at_xpath("//*[local-name()='iTiDE']")&.text&.to_i).to eq(5)
  end
end

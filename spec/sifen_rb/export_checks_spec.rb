# frozen_string_literal: true

RSpec.describe SifenRb::Export::Checks do
  it "dice qué le falta al cliente" do
    expect(described_class.client(name: "Ana", address: " ", country: nil)).to eq([
      "Exportación: falta el nombre del cliente (al menos 4 caracteres)",
      "Exportación: falta la dirección del cliente",
      "Exportación: elija el país del cliente"
    ])
    expect(described_class.client(name: "Ana Gómez", address: "Calle 1", country: "BRA")).to eq([])
  end

  it "exige los datos obligatorios y un país de destino extranjero" do
    issues = described_class.data("destination_country" => "PRY")

    expect(issues).to include("Exportación: falta Condición de Negociación", "Exportación: el país de destino no es válido")
    complete = { "negotiation_terms" => "FOB", "destination_country" => "BRA", "carrier" => "Fletes" }
    expect(described_class.data(complete)).to eq([])
  end
end

require "spec_helper"

RSpec.describe SifenRb::Qr do
  # Ejemplo del manual técnico v150 §13.8.4 (CSC genérico de pruebas 0001).
  let(:manual_params) do
    {
      environment: "production", cdc: "01444444017001001001452822017012515873260988",
      issued_at: Time.utc(2017, 1, 25, 9, 35, 17), total: 300_000, vat_total: 27_272, items_count: 2,
      digest_value: "yzGYhUx1/XYYzksWB+fPR3Qc50c=", csc_id: "0001", csc: "ABCD0000000000000000000000000000",
      receiver: { ruc: "88899990" }
    }
  end

  it "reproduce la URL del manual, con su hash" do
    expect(described_class.url(**manual_params)).to eq(
      "https://ekuatia.set.gov.py/consultas/qr?nVersion=150&Id=01444444017001001001452822017012515873260988" \
      "&dFeEmiDE=323031372d30312d32355430393a33353a3137&dRucRec=88899990&dTotGralOpe=300000&dTotIVA=27272&cItems=2" \
      "&DigestValue=797a4759685578312f5859597a6b7357422b6650523351633530633d&IdCSC=0001" \
      "&cHashQR=97ddbb3c1e7d65af03a70ffe21f2b34846ab1c89e0566c35222086766b7374ed"
    )
  end

  it "usa la URL de consulta del ambiente de pruebas" do
    expect(described_class.url(**manual_params, environment: "test")).to start_with("https://ekuatia.set.gov.py/consultas-test/qr?")
  end

  it "no incluye el CSC en la URL" do
    expect(described_class.url(**manual_params)).not_to include(manual_params[:csc])
  end

  it "identifica al receptor por documento o con 0 si no hay datos" do
    expect(described_class.url(**manual_params, receiver: { document_number: "1234567" })).to include("&dNumIDRec=1234567&")
    expect(described_class.url(**manual_params, receiver: {})).to include("&dNumIDRec=0&")
  end

  it "completa con 0 los totales en blanco y conserva los decimales" do
    expect(described_class.url(**manual_params, total: 0, vat_total: 0)).to include("&dTotGralOpe=0&dTotIVA=0&")
    expect(described_class.url(**manual_params, total: BigDecimal("300000.50"))).to include("&dTotGralOpe=300000.5&")
  end
end

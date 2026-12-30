# frozen_string_literal: true

require "spec_helper"

RSpec.describe SifenRb::QrBuilder do
  # Example of the Manual Técnico v150, section 13.8.4.
  let(:values) do
    {
      environment: :production,
      cdc: "01444444017001001001452822017012515873260988",
      issued_at: "2017-01-25T09:35:17",
      receptor_key: :dRucRec,
      receptor_id: "88899990",
      total: "300000",
      total_iva: "27272",
      items_count: 2,
      digest_value: "yzGYhUx1/XYYzksWB+fPR3Qc50c=",
      csc_id: "0001",
      csc: "ABCD0000000000000000000000000000"
    }
  end

  it "builds the URL of the manual example without the secret" do
    url = described_class.build(**values)

    expect(url).to eq(
      "https://ekuatia.set.gov.py/consultas/qr?nVersion=150" \
      "&Id=01444444017001001001452822017012515873260988" \
      "&dFeEmiDE=323031372d30312d32355430393a33353a3137&dRucRec=88899990" \
      "&dTotGralOpe=300000&dTotIVA=27272&cItems=2" \
      "&DigestValue=797a4759685578312f5859597a6b7357422b6650523351633530633d&IdCSC=0001" \
      "&cHashQR=97ddbb3c1e7d65af03a70ffe21f2b34846ab1c89e0566c35222086766b7374ed"
    )
  end

  it "uses the test page and writes 0 for empty values" do
    url = described_class.build(**values.merge(environment: :test, receptor_key: :dNumIDRec,
                                               receptor_id: nil, total_iva: nil))

    expect(url).to start_with("https://ekuatia.set.gov.py/consultas-test/qr?")
    expect(url).to include("&dNumIDRec=0&", "&dTotIVA=0&")
  end
end

require "spec_helper"

RSpec.describe SifenRb::Cdc do
  # Ejemplo del manual técnico v150 §10.1: RUC 44444401-7, factura 001-001-0014528.
  let(:manual_cdc) { "01444444017001001001452822017012515873260988" }

  it "arma el CDC del ejemplo del manual" do
    cdc = described_class.build(document_type: 1, ruc: "44444401", ruc_check_digit: 7, establishment: "001", expedition_point: "001",
                                number: 14_528, taxpayer_type: 2, date: Date.new(2017, 1, 25), emission_type: 1,
                                security_code: "587326098")

    expect(cdc).to eq(manual_cdc)
    expect(cdc.length).to eq(44)
  end

  it "completa con ceros a la izquierda cada componente" do
    cdc = described_class.build(document_type: 1, ruc: "123456", ruc_check_digit: 0, establishment: 1, expedition_point: 2,
                                number: 3, taxpayer_type: 1, date: Date.new(2026, 1, 2), security_code: 7)

    expect(cdc[0, 24]).to eq("01" "00123456" "0" "001" "002" "0000003")
    expect(cdc[34, 9]).to eq("000000007")
  end

  it "valida el dígito verificador" do
    expect(described_class.valid?(manual_cdc)).to be(true)
    expect(described_class.valid?(manual_cdc[0, 43] + "9")).to be(false)
    expect(described_class.valid?("123")).to be(false)
    expect(described_class.valid?(nil)).to be(false)
  end

  it "lo muestra en grupos de cuatro como el KuDE" do
    expect(described_class.formatted(manual_cdc)).to eq("0144 4444 0170 0100 1001 4528 2201 7012 5158 7326 0988")
  end

  it "rechaza componentes no numéricos o demasiado largos" do
    args = { document_type: 1, ruc: "44444401", ruc_check_digit: 7, establishment: "001", expedition_point: "001",
             number: 1, taxpayer_type: 2, date: Date.new(2026, 1, 1), security_code: "1" }

    expect { described_class.build(**args, number: "12A") }.to raise_error(ArgumentError)
    expect { described_class.build(**args, number: 12_345_678) }.to raise_error(ArgumentError, /excede 7/)
  end

  describe ".generate_security_code" do
    it "genera 9 dígitos y nunca el número de documento" do
      codes = Array.new(50) { described_class.generate_security_code(number: 1) }

      expect(codes).to all(match(/\A\d{9}\z/))
      expect(codes.uniq.size).to be > 40
    end

    it "reintenta si el azar coincide con el número del documento" do
      allow(SecureRandom).to receive(:random_number).and_return(42, 587_326_098)

      expect(described_class.generate_security_code(number: 42)).to eq("587326098")
    end
  end
end

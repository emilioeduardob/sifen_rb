require "spec_helper"

RSpec.describe SifenRb::Modulo11 do
  it "calcula el dígito verificador del RUC" do
    expect(described_class.digit("80012345")).to eq(0)
    expect(described_class.digit("44444401")).to eq(7)
  end

  it "devuelve 0 cuando el resto es 0 o 1" do
    expect(described_class.digit("0")).to eq(0) # suma 0
    expect(described_class.digit("6")).to eq(0) # 6*2 = 12, resto 1
    expect(described_class.digit("5")).to eq(1) # 5*2 = 10, resto 10
  end

  it "repite los pesos desde 2 después del 11" do
    # Pesos de derecha a izquierda: 2, 3, ..., 11, 2, 3. El "1" inicial de 12 dígitos
    # pesa 3: suma 3, resto 3, dígito 11 - 3 = 8.
    expect(described_class.digit("100000000000")).to eq(8)
  end
end

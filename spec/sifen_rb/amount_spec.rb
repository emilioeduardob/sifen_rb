require "spec_helper"

RSpec.describe SifenRb::Amount do
  it "no deja ceros sobrantes ni decimales vacíos" do
    expect(described_class.format(BigDecimal("110000.00"))).to eq("110000")
    expect(described_class.format(BigDecimal("100.50"))).to eq("100.5")
    expect(described_class.format(0)).to eq("0")
    expect(described_class.format(BigDecimal("0.0"))).to eq("0")
  end

  it "conserva los ceros del entero y limita a 8 decimales" do
    expect(described_class.format(100)).to eq("100")
    expect(described_class.format(BigDecimal("1.123456789"))).to eq("1.12345679")
    expect(described_class.format(BigDecimal("-10.50"))).to eq("-10.5")
  end
end

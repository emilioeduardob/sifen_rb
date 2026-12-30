require "spec_helper"

RSpec.describe SifenRb::Certificate do
  it "extrae los datos de un certificado válido" do
    cert = described_class.open(build_p12, "secret")

    expect(cert.ruc).to eq("80012345-0")
    expect(cert.subject).to include("EMPRESA DE PRUEBA S.A.")
    expect(cert.fingerprint).to match(/\A([0-9A-F]{2}:){31}[0-9A-F]{2}\z/)
    expect(cert.key_bits).to eq(2048)
    expect(cert.problems).to be_empty
  end

  it "toma el RUC del nombre alternativo cuando el serialNumber del sujeto es la cédula" do
    cert = described_class.open(build_p12(ruc: "CI1234567", san_ruc: "RUC80012345-0"), "secret")

    expect(cert.ruc).to eq("80012345-0")
    expect(cert.problems).to be_empty
  end

  it "rechaza una contraseña incorrecta" do
    expect { described_class.open(build_p12, "otra") }
      .to raise_error(described_class::Error, /contraseña incorrecta/)
  end

  it "rechaza un archivo que no es un .p12" do
    expect { described_class.open("no es un p12", "secret") }.to raise_error(described_class::Error)
    expect { described_class.open("", "secret") }.to raise_error(described_class::Error, /vacío/)
  end

  it "señala un certificado vencido" do
    cert = described_class.open(build_p12(not_before: (Time.now - 2 * 365 * 86_400), not_after: (Time.now - 86_400)), "secret")
    expect(cert.problems.join).to include("vencido")
  end

  it "exige clientAuth, firma digital, RUC y clave de 2048 bits" do
    expect(described_class.open(build_p12(client_auth: false), "secret").problems.join).to include("clientAuth")
    expect(described_class.open(build_p12(ruc: nil), "secret").problems.join).to include("RUC")
    expect(described_class.open(build_p12(bits: 1024), "secret").problems.join).to include("2048")
  end
end

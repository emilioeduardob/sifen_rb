require "spec_helper"

RSpec.describe SifenRb::Receiver do
  def receiver_for(name: "CLIENTE DE PRUEBA", ruc: nil, total: 100_000, email: nil)
    described_class.build(name: name, document: ruc, total: total, email: email)
  end

  it "lleva el correo del cliente identificado (contribuyente, cédula u otro documento)" do
    expect(receiver_for(ruc: "80012345-0", email: "ana@gmail.com").email).to eq("ana@gmail.com")
    expect(receiver_for(ruc: "1234567", email: "ana@gmail.com").email).to eq("ana@gmail.com")
    expect(receiver_for(name: "María López", email: "ana@gmail.com").email).to eq("ana@gmail.com")
    expect(receiver_for(ruc: "80012345-0").email).to be_nil
  end

  it "un innominado no lleva correo" do
    expect(receiver_for(name: "", email: "ana@gmail.com").email).to be_nil
  end

  it "identifica a un contribuyente por su RUC y valida el DV" do
    receiver = receiver_for(ruc: "80012345-0")

    expect(receiver).to be_contributor
    expect([ receiver.ruc, receiver.check_digit ]).to eq(%w[80012345 0])
    expect(receiver.operation_type).to eq(1)
    expect(receiver.taxpayer_type).to eq(2) # empieza con 80: persona jurídica
    expect(receiver.qr_identification).to eq(ruc: "80012345")
  end

  it "toma como persona física a un RUC que no empieza con 80" do
    expect(receiver_for(ruc: "44444401-7").taxpayer_type).to eq(1)
  end

  it "rechaza un RUC con DV incorrecto o sin nombre" do
    expect { receiver_for(ruc: "80012345-5") }.to raise_error(SifenRb::Error, /RUC del cliente inválido/)
    expect { receiver_for(name: "", ruc: "80012345-0") }.to raise_error(SifenRb::Error, /nombre del cliente/)
  end

  it "trata un número sin guion como cédula paraguaya (no contribuyente)" do
    receiver = receiver_for(ruc: "1.234.567")

    expect(receiver).not_to be_contributor
    expect([ receiver.document_type, receiver.document_number ]).to eq([ 1, "1234567" ])
    expect(receiver.operation_type).to eq(2)
    expect(receiver.qr_identification).to eq(document_number: "1234567")
  end

  it "emite innominado cuando no hay nombre ni documento" do
    receiver = receiver_for(name: "", ruc: nil)

    expect([ receiver.document_type, receiver.document_number, receiver.name ]).to eq([ 5, "0", "Sin Nombre" ])
  end

  it "no permite innominado desde Gs. 60.000.000" do
    expect { receiver_for(name: "", total: 60_000_000) }.to raise_error(SifenRb::Error, /innominada/)
    expect { receiver_for(name: "", total: 59_999_999) }.not_to raise_error
  end

  it "usa tipo Otro con un nombre pero sin documento, o con un documento desconocido" do
    expect(receiver_for(name: "María López").document_type).to eq(9)
    other = receiver_for(ruc: "PAS-998877")
    expect([ other.document_type, other.document_number ]).to eq([ 9, "PAS-998877" ])
  end
end

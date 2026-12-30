require "spec_helper"

RSpec.describe SifenRb::SimulatedTransport do
  let(:transport) { described_class.new }
  let(:setting) { sifen_setting }
  let(:client) { SifenRb::Client.new(setting, transport: transport) }
  let(:issued) { issue(setting: setting) }

  it "aprueba un DE válido y responde la consulta por CDC" do
    expect(client.query(issued.cdc).outcome).to eq(:not_found)
    expect(client.receive(issued.xml_signed)).to have_attributes(outcome: :approved, code: "0260")
    expect(client.query(issued.cdc).outcome).to eq(:found)
    expect(client.receive(issued.xml_signed)).to have_attributes(outcome: :rejected, code: "1002")
  end

  it "rechaza un DE alterado después de firmar" do
    expect(client.receive(issued.xml_signed.sub("<dEst>001</dEst>", "<dEst>002</dEst>"))).to have_attributes(code: "0141")
  end

  it "recibe un lote y entrega el resultado de cada DE" do
    other = issue(sifen_document(number: 2), setting: setting)
    queued = client.receive_batch([ issued.xml_signed, other.xml_signed ])
    result = client.query_batch(queued.batch_number)

    expect(queued.outcome).to eq(:queued)
    expect(result.outcome).to eq(:processed)
    expect(result.items.map { |item| [ item.cdc, item.outcome ] }).to eq([ [ issued.cdc, :approved ], [ other.cdc, :approved ] ])
  end

  it "cancela un DE recibido" do
    client.receive(issued.xml_signed)
    event = SifenRb::Emitter.new(setting).cancellation(event_id: 1, cdc: issued.cdc, reason: "Error de carga")

    expect(client.send_event(event.xml_signed)).to have_attributes(outcome: :approved, code: "0600")
  end

  it "responde la consulta de RUC" do
    transport.register_ruc("80012345", "EMPRESA SA")

    expect(client.query_ruc("80012345")).to have_attributes(outcome: :found, name: "EMPRESA SA")
    expect(client.query_ruc("80099999").outcome).to eq(:not_found)
  end

  it "permite programar fallos" do
    transport.script(:timeout, :approve_then_timeout)

    expect(client.receive(issued.xml_signed).message).to include("timeout")
    expect(client.receive(issued.xml_signed).outcome).to eq(:retryable)
    expect(client.query(issued.cdc).outcome).to eq(:found)
  end
end

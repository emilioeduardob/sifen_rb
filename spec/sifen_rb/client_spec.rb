require "spec_helper"

RSpec.describe SifenRb::Client do
  let(:setting) { sifen_setting }
  let(:ns) { SifenRb::XML_NAMESPACE }

  def transport_with(code: 200, body: "")
    Class.new do
      define_singleton_method(:requests) { @requests ||= [] }
      define_singleton_method(:post) { |url, envelope, _credentials| requests << [ url, envelope ]; Struct.new(:code, :body).new(code, body) }
    end
  end

  def reception_body(state: "Aprobado", code: "0260", message: "Autorización del DE satisfactoria", protocol: "47000000001")
    <<~XML
      <env:Envelope xmlns:env="http://www.w3.org/2003/05/soap-envelope"><env:Body>
      <ns2:rRetEnviDe xmlns:ns2="#{ns}"><ns2:rProtDe><ns2:Id>0180</ns2:Id><ns2:dFecProc>2026-10-22T10:00:00</ns2:dFecProc>
      <ns2:dEstRes>#{state}</ns2:dEstRes>#{"<ns2:dProtAut>#{protocol}</ns2:dProtAut>" if protocol}
      <ns2:gResProc><ns2:dCodRes>#{code}</ns2:dCodRes><ns2:dMsgRes>#{message}</ns2:dMsgRes></ns2:gResProc>
      </ns2:rProtDe></ns2:rRetEnviDe></env:Body></env:Envelope>
    XML
  end

  def client_for(transport) = described_class.new(setting, transport: transport)

  describe "#receive" do
    let(:signed_xml) { "<?xml version=\"1.0\" encoding=\"UTF-8\"?><rDE xmlns=\"#{ns}\"><dVerFor>150</dVerFor></rDE>\n" }

    it "envía el DE firmado, sin la declaración XML, al servicio de recepción del ambiente" do
      transport = transport_with(body: reception_body)

      client_for(transport).receive(signed_xml)

      url, envelope = transport.requests.first
      expect(url).to eq("https://sifen-test.set.gov.py/de/ws/sync/recibe.wsdl")
      expect(envelope).to include("<xDE><rDE xmlns=\"#{ns}\"><dVerFor>150</dVerFor></rDE></xDE>")
      expect(envelope).not_to include("\n")
      expect(envelope.scan("<?xml").size).to eq(1)
      expect(envelope[/<dId>(\d+)<\/dId>/, 1].length).to be <= 15
    end

    it "interpreta un DE aprobado" do
      result = client_for(transport_with(body: reception_body)).receive(signed_xml)

      expect(result.outcome).to eq(:approved)
      expect([ result.code, result.protocol ]).to eq([ "0260", "47000000001" ])
      expect(result.processed_at).not_to be_nil
    end

    it "interpreta un DE aprobado con observaciones" do
      result = client_for(transport_with(body: reception_body(state: "Aprobado con observación", code: "1234", message: "Observación"))).receive(signed_xml)

      expect(result.outcome).to eq(:approved_with_observations)
    end

    it "interpreta un rechazo y conserva los mensajes" do
      body = reception_body(state: "Rechazado", code: "1311", message: "RUC inválido", protocol: nil)

      result = client_for(transport_with(body: body)).receive(signed_xml)

      expect(result.outcome).to eq(:rejected)
      expect(result.message).to eq("1311 — RUC inválido")
    end

    it "toma el servidor ocupado (0161/0162) como algo para reintentar, no como rechazo" do
      %w[0161 0162].each do |code|
        result = client_for(transport_with(body: reception_body(state: "Rechazado", code: code, message: "ocupado", protocol: nil))).receive(signed_xml)
        expect(result.outcome).to eq(:retryable)
      end
    end

    it "lee la respuesta aunque el estado venga dentro de gResProc (como en el ejemplo del manual)" do
      body = <<~XML
        <env:Envelope xmlns:env="http://www.w3.org/2003/05/soap-envelope"><env:Body><ns2:rRetEnviDe xmlns:ns2="#{ns}"><ns2:rProtDe>
        <ns2:dId>0180</ns2:dId><ns2:gResProc><ns2:dEstRes>Rechazado</ns2:dEstRes><ns2:dProtAut>0000000000</ns2:dProtAut>
        <ns2:dCodRes>0160</ns2:dCodRes><ns2:dMsgRes>XML malformado</ns2:dMsgRes></ns2:gResProc></ns2:rProtDe></ns2:rRetEnviDe></env:Body></env:Envelope>
      XML

      result = client_for(transport_with(body: body)).receive(signed_xml)

      expect([ result.outcome, result.code ]).to eq([ :rejected, "0160" ])
    end

    it "reintenta ante HTTP distinto de 200, SOAP Fault, cuerpo ilegible o corte de conexión" do
      expect(client_for(transport_with(code: 503, body: "")).receive(signed_xml)).to have_attributes(outcome: :retryable, message: "SIFEN respondió HTTP 503")

      fault = "<env:Envelope xmlns:env=\"http://www.w3.org/2003/05/soap-envelope\"><env:Body><env:Fault><env:Reason>Server Error</env:Reason></env:Fault></env:Body></env:Envelope>"
      expect(client_for(transport_with(body: fault)).receive(signed_xml).message).to include("Server Error")

      expect(client_for(transport_with(body: "no es xml")).receive(signed_xml).outcome).to eq(:retryable)

      broken = Class.new { def self.post(*) = raise(SifenRb::Transport::Error, "No se pudo conectar con SIFEN: timeout") }
      expect(client_for(broken).receive(signed_xml)).to have_attributes(outcome: :retryable, message: /timeout/)
    end
  end

  describe "#query" do
    def query_body(code, message, content = "")
      <<~XML
        <env:Envelope xmlns:env="http://www.w3.org/2003/05/soap-envelope"><env:Body><ns2:rEnviConsDeResponse xmlns:ns2="#{ns}">
        <ns2:dFecProc>2026-10-22T10:00:00</ns2:dFecProc><ns2:dCodRes>#{code}</ns2:dCodRes><ns2:dMsgRes>#{message}</ns2:dMsgRes>#{content}
        </ns2:rEnviConsDeResponse></env:Body></env:Envelope>
      XML
    end

    it "pide el CDC al servicio de consulta" do
      transport = transport_with(body: query_body("0420", "CDC inexistente"))

      client_for(transport).query("0180" * 11)

      url, envelope = transport.requests.first
      expect(url).to eq("https://sifen-test.set.gov.py/de/ws/consultas/consulta.wsdl")
      expect(envelope).to include("<rEnviConsDeRequest xmlns=\"#{ns}\">").and include("<dCDC>#{'0180' * 11}</dCDC>")
    end

    it "distingue CDC encontrado, inexistente y cualquier otra respuesta" do
      found = client_for(transport_with(body: query_body("0422", "CDC encontrado", "<ns2:xContenDE><ns2:dProtAut>47000000009</ns2:dProtAut></ns2:xContenDE>"))).query("1")
      expect([ found.outcome, found.protocol ]).to eq([ :found, "47000000009" ])

      expect(client_for(transport_with(body: query_body("0420", "CDC inexistente"))).query("1").outcome).to eq(:not_found)
      expect(client_for(transport_with(body: query_body("0421", "RUC Certificado sin permiso"))).query("1").outcome).to eq(:retryable)
    end
  end

  describe "#send_event" do
    let(:event_xml) { "<?xml version=\"1.0\" encoding=\"UTF-8\"?><gGroupGesEve xmlns=\"#{ns}\"><rGesEve/></gGroupGesEve>" }

    def event_body(state: "Aprobado", code: "0600", message: "Evento registrado correctamente", protocol: "47000000002")
      <<~XML
        <env:Envelope xmlns:env="http://www.w3.org/2003/05/soap-envelope"><env:Body>
        <ns2:rRetEnviEventoDe xmlns:ns2="#{ns}"><ns2:dFecProc>2026-10-29T10:00:00</ns2:dFecProc>
        <ns2:gResProcEVe><ns2:dEstRes>#{state}</ns2:dEstRes>#{"<ns2:dProtAut>#{protocol}</ns2:dProtAut>" if protocol}
        <ns2:id>7</ns2:id><ns2:gResProc><ns2:dCodRes>#{code}</ns2:dCodRes><ns2:dMsgRes>#{message}</ns2:dMsgRes></ns2:gResProc>
        </ns2:gResProcEVe></ns2:rRetEnviEventoDe></env:Body></env:Envelope>
      XML
    end

    it "envía el evento, sin la declaración XML, al servicio de eventos del ambiente" do
      transport = transport_with(body: event_body)

      client_for(transport).send_event(event_xml)

      url, envelope = transport.requests.first
      expect(url).to eq("https://sifen-test.set.gov.py/de/ws/eventos/evento.wsdl")
      expect(envelope).to include("<rEnviEventoDe xmlns=\"#{ns}\"><dId>").and include("<dEvReg><gGroupGesEve")
      expect(envelope).not_to include("<?xml version=\"1.0\" encoding=\"UTF-8\"?><gGroupGesEve")
    end

    it "devuelve el evento aprobado con su protocolo" do
      result = client_for(transport_with(body: event_body)).send_event(event_xml)

      expect(result).to have_attributes(outcome: :approved, code: "0600", protocol: "47000000002")
      expect(result.processed_at).not_to be_nil
    end

    it "devuelve el rechazo con el motivo" do
      result = client_for(transport_with(body: event_body(state: "Rechazado", code: "4001", message: "Plazo vencido", protocol: nil))).send_event(event_xml)

      expect(result).to have_attributes(outcome: :rejected, code: "4001", message: "4001 — Plazo vencido")
    end

    it "trata el servidor ocupado (0161), el HTTP distinto de 200 y las respuestas no reconocidas como reintentables" do
      busy = event_body(state: "Rechazado", code: "0161", message: "Servidor ocupado", protocol: nil)
      fault = "<env:Envelope xmlns:env=\"http://www.w3.org/2003/05/soap-envelope\"><env:Body><env:Fault>Error interno</env:Fault></env:Body></env:Envelope>"

      expect(client_for(transport_with(body: busy)).send_event(event_xml).outcome).to eq(:retryable)
      expect(client_for(transport_with(code: 503, body: "")).send_event(event_xml).outcome).to eq(:retryable)
      expect(client_for(transport_with(body: fault)).send_event(event_xml)).to have_attributes(outcome: :retryable, message: "Error interno")
      expect(client_for(transport_with(body: "<html/>")).send_event(event_xml).outcome).to eq(:retryable)
    end
  end
end

# frozen_string_literal: true

require "nokogiri"
require "zip"
require "base64"
require "cgi"
require "stringio"

module SifenRb
  # SIFEN simulado, para desarrollo y pruebas sin certificado ni conexión (SIFEN_TRANSPORT=simulated,
  # nunca en producción). Implementa la misma interfaz que Transport (`post`) y responde con los
  # mensajes reales de recepción y consulta.
  #
  # Por defecto actúa como un SIFEN básico: extrae el DE del sobre SOAP y lo valida contra los XSD
  # oficiales y su firma, como un documento independiente; si es válido lo aprueba (0260), si no lo
  # rechaza. Recuerda los CDC recibidos para responder la consulta y detectar duplicados.
  # También simula el lote asíncrono: la recepción valida cada DE del zip, los aprueba o rechaza y
  # devuelve un número de lote; la consulta devuelve el resultado de cada uno (`:batch_processing`
  # responde "en procesamiento" y `:batch_unknown`, "lote inexistente", en la próxima consulta).
  # `script` encola comportamientos para el próximo pedido (uno por llamada):
  #   :timeout, :http_503, :busy (0161), :approved_with_observation, :approve_then_timeout,
  #   [:reject, "1234", "mensaje"], [:http, 500]
  class SimulatedTransport
    Response = Struct.new(:code, :body)

    NS = XML_NAMESPACE
    FIRST_PROTOCOL = 47_000_000_000
    FIRST_BATCH = 90_000_000_000
    BATCH_RECEPTION_SCHEMA = File.join(XSD_DIR, "WS_SiRecepLoteDE_v141.xsd")

    attr_reader :requests

    def self.shared = @shared ||= new

    def initialize
      @requests = []
      @behaviors = []
      @received = {}
      @protocol = FIRST_PROTOCOL
      @batch_number = FIRST_BATCH
      @batches = {}
      @contributors = {}
    end

    def script(*behaviors)
      @behaviors.concat(behaviors)
      self
    end

    # Da de alta un contribuyente para la consulta de RUC (sin DV). Los no registrados responden «no existe».
    def register_ruc(ruc, name, status: "ACTIVO", electronic_invoicing: true)
      @contributors[ruc.to_s] = { name: name, status: status, electronic_invoicing: electronic_invoicing }
      self
    end

    def reset!
      @requests.clear
      @behaviors.clear
      @received.clear
      @batches.clear
      @contributors.clear
    end

    def received?(cdc) = @received.key?(cdc)

    def post(url, body, _credentials = nil)
      @requests << { url: url, body: body }
      behavior = @behaviors.shift
      return scripted(behavior, body) if behavior

      return ruc_response(body) if url.include?("consulta-ruc")
      return default_event(body) if url.include?("evento")
      return default_batch_reception(body) if url.include?("recibe-lote")
      return batch_query_response(body) if url.include?("consulta-lote")

      url.include?("consulta") ? query_response(body) : default_reception(body)
    end

    private

    def timestamp = SifenRb.local(Time.now).strftime("%Y-%m-%dT%H:%M:%S%:z")

    def scripted(behavior, body)
      kind, *args = Array(behavior)
      case kind
      when :timeout then raise Transport::Error, "No se pudo conectar con SIFEN: timeout (simulado)"
      when :http_503 then Response.new(503, "Service Unavailable")
      when :http then Response.new(args.first, "error")
      when :batch_processing then batch_status_response("0361", "Lote en procesamiento")
      when :batch_unknown then batch_status_response("0360", "Número de lote inexistente")
      when :busy then rejected(body, "0161", "Servidor de procesamiento momentáneamente sin respuesta")
      when :reject then rejected(body, args[0], args[1])
      when :approved_with_observation then approve(body, "Aprobado con observación", "0260", "Autorización del DE satisfactoria (con observaciones)")
      when :approve_then_timeout
        approve(body, "Aprobado", "0260", "Autorización del DE satisfactoria")
        raise Transport::Error, "No se pudo conectar con SIFEN: timeout (simulado)"
      else raise ArgumentError, "Comportamiento simulado desconocido: #{behavior.inspect}"
      end
    end

    def rejected(body, code, message)
      return batch_reception_response(nil, code, message) if body.include?("rEnvioLote")
      return event_response(event_id_of(body), "Rechazado", code, message) if body.include?("rEnviEventoDe")

      reception_response(cdc_of(body), "Rechazado", code, message)
    end

    # Evento de cancelación: valida el esquema y la firma del <gGroupGesEve>; si el DE se recibió y
    # no está cancelado, lo marca como cancelado.
    def default_event(body)
      group = extract_event(body)
      id = event_id_of(body)
      problem = event_problem(group)
      return event_response(id, "Rechazado", *problem) if problem

      return invalidation_response(id, Nokogiri::XML(group)) if group.include?("rGeVeInu")

      cdc = Nokogiri::XML(group).at_xpath("//*[local-name()='rGeVeCan']/*[local-name()='Id']")&.text
      known = @received[cdc]
      return event_response(id, "Rechazado", "4003", "El CDC no existe (simulado)") unless known
      return event_response(id, "Rechazado", "4004", "El DE ya está cancelado (simulado)") if known[:state] == "Cancelado"

      @protocol += 1
      known[:state] = "Cancelado"
      event_response(id, "Aprobado", "0600", "Evento registrado correctamente", protocol: @protocol)
    end

    # Inutilización de un rango: se acepta si ningún DE recibido usa un número del rango en ese
    # establecimiento y punto de expedición (y tipo); si no, se rechaza (4005, simulado).
    def invalidation_response(id, group)
      field = ->(name) { group.at_xpath("//*[local-name()='rGeVeInu']/*[local-name()='#{name}']")&.text.to_s }
      range = field.("dNumIn").to_i..field.("dNumFin").to_i
      used = @received.keys.any? do |cdc|
        cdc[0, 2].to_i == field.("iTiDE").to_i && cdc[11, 3] == field.("dEst") && cdc[14, 3] == field.("dPunExp") && range.cover?(cdc[17, 7].to_i)
      end
      return event_response(id, "Rechazado", "4005", "El rango contiene documentos aprobados (simulado)") if used

      @protocol += 1
      event_response(id, "Aprobado", "0600", "Evento registrado correctamente", protocol: @protocol)
    end

    def ruc_response(body)
      ruc = Nokogiri::XML(body).at_xpath("//*[local-name()='dRUCCons']")&.text.to_s
      contributor = @contributors[ruc]
      inner =
        if contributor
          "<ns2:dCodRes>0502</ns2:dCodRes><ns2:dMsgRes>RUC encontrado</ns2:dMsgRes><ns2:xContRUC><ns2:dRUCCons>#{ruc}</ns2:dRUCCons>" \
            "<ns2:dRazCons>#{CGI.escapeHTML(contributor[:name])}</ns2:dRazCons><ns2:dCodEstCons>ACT</ns2:dCodEstCons>" \
            "<ns2:dDesEstCons>#{contributor[:status]}</ns2:dDesEstCons>" \
            "<ns2:dRUCFactElec>#{contributor[:electronic_invoicing] ? 'S' : 'N'}</ns2:dRUCFactElec></ns2:xContRUC>"
        else
          "<ns2:dCodRes>0500</ns2:dCodRes><ns2:dMsgRes>RUC inexistente</ns2:dMsgRes>"
        end
      Response.new(200, "<env:Envelope xmlns:env=\"http://www.w3.org/2003/05/soap-envelope\"><env:Body><ns2:rResEnviConsRUC xmlns:ns2=\"#{NS}\">#{inner}</ns2:rResEnviConsRUC></env:Body></env:Envelope>")
    end

    # [código, mensaje] del primer defecto del evento, o nil si es válido.
    def event_problem(group)
      return [ "0160", "XML malformado" ] if group.nil?

      schema = SchemaValidator.errors(group, schema_path: SchemaValidator::EVENT_SCHEMA_PATH)
      return [ "1000", "El evento no cumple el esquema: #{schema.first}" ] if schema.any?

      signature = SignatureVerifier.errors(group)
      [ "0141", "Firma digital inválida: #{signature.first}" ] if signature.any?
    end

    def event_response(id, state, code, message, protocol: nil)
      Response.new(200, <<~XML)
        <env:Envelope xmlns:env="http://www.w3.org/2003/05/soap-envelope"><env:Header/><env:Body>
        <ns2:rRetEnviEventoDe xmlns:ns2="#{NS}"><ns2:dFecProc>#{timestamp}</ns2:dFecProc>
        <ns2:gResProcEVe><ns2:dEstRes>#{state}</ns2:dEstRes>#{"<ns2:dProtAut>#{protocol}</ns2:dProtAut>" if protocol}
        <ns2:id>#{id}</ns2:id><ns2:gResProc><ns2:dCodRes>#{code}</ns2:dCodRes><ns2:dMsgRes>#{CGI.escapeHTML(message)}</ns2:dMsgRes></ns2:gResProc>
        </ns2:gResProcEVe></ns2:rRetEnviEventoDe></env:Body></env:Envelope>
      XML
    end

    def extract_event(body)
      Nokogiri::XML(body).at_xpath("//*[local-name()='dEvReg']/*[local-name()='gGroupGesEve']")&.to_xml(save_with: Nokogiri::XML::Node::SaveOptions::AS_XML)
    end

    def event_id_of(body) = Nokogiri::XML(body).at_xpath("//*[local-name()='rEve']/@Id")&.value.to_i

    def default_reception(body)
      cdc = cdc_of(body)
      return reception_response(cdc, "Rechazado", "1002", "CDC duplicado (simulado)") if @received.key?(cdc)

      problems = problems_with(body)
      return reception_response(cdc, "Rechazado", problems.first[0], problems.first[1]) if problems.any?

      approve(body, "Aprobado", "0260", "Autorización del DE satisfactoria")
    end

    # Valida el DE como un documento independiente (SIFEN procesa el contenido de <xDE>).
    def problems_with(body) = problems_for_rde(extract_rde(body))

    def problems_for_rde(rde)
      return [ [ "0160", "XML malformado" ] ] if rde.nil?

      schema = SchemaValidator.errors(rde)
      return [ [ "1000", "El DE no cumple el esquema: #{schema.first}" ] ] if schema.any?

      signature = SignatureVerifier.errors(rde)
      signature.any? ? [ [ "0141", "Firma digital inválida: #{signature.first}" ] ] : []
    end

    def approve(body, state, code, message)
      cdc = cdc_of(body)
      reception_response(cdc, state, code, message, protocol: register(cdc, state))
    end

    def register(cdc, state)
      @protocol += 1
      @received[cdc] = { protocol: @protocol, state: state }
      @protocol
    end

    # --- Lote asíncrono ---

    def default_batch_reception(body)
      request = Nokogiri::XML(body).at_xpath("//*[local-name()='rEnvioLote']")
      schema = request && SchemaValidator.errors(request.to_xml(save_with: Nokogiri::XML::Node::SaveOptions::AS_XML), schema_path: BATCH_RECEPTION_SCHEMA)
      return batch_reception_response(nil, "0301", "Lote no encolado: #{schema&.first || 'XML malformado'}") if request.nil? || schema.any?

      documents = unzip_batch(request.at_xpath("./*[local-name()='xDE']")&.text)
      return batch_reception_response(nil, "0301", "Lote no encolado: el zip no contiene un <rLoteDE>") if documents.nil?
      return batch_reception_response(nil, "0301", "Lote no encolado: un lote lleva de 1 a 50 documentos") unless (1..50).cover?(documents.size)

      @batch_number += 1
      @batches[@batch_number] = documents.map { |rde| process_batch_document(rde) }
      batch_reception_response(@batch_number, "0300", "Lote recibido con éxito")
    end

    # Los <rDE> del <rLoteDE> del zip, o nil si no es un lote válido.
    def unzip_batch(encoded)
      data = Base64.strict_decode64(encoded.to_s.gsub(/\s+/, ""))
      xml = Zip::InputStream.open(StringIO.new(data)) { |zip| zip.get_next_entry&.then { zip.read } }
      root = Nokogiri::XML(xml.to_s).root
      return nil unless root&.name == "rLoteDE"

      root.xpath("./*[local-name()='rDE']").map { |node| node.to_xml(save_with: Nokogiri::XML::Node::SaveOptions::AS_XML) }
    rescue ArgumentError, Zip::Error
      nil
    end

    # Mismo criterio que la recepción síncrona, DE por DE.
    def process_batch_document(rde)
      cdc = Nokogiri::XML(rde).at_xpath("/*/*[local-name()='DE']/@Id")&.value
      return { cdc: cdc, state: "Rechazado", code: "1002", message: "CDC duplicado (simulado)" } if @received.key?(cdc)

      problem = problems_for_rde(rde).first
      return { cdc: cdc, state: "Rechazado", code: problem[0], message: problem[1] } if problem

      { cdc: cdc, state: "Aprobado", code: "0260", message: "Autorización del DE satisfactoria", protocol: register(cdc, "Aprobado") }
    end

    def batch_reception_response(number, code, message)
      Response.new(200, <<~XML)
        <env:Envelope xmlns:env="http://www.w3.org/2003/05/soap-envelope"><env:Header/><env:Body>
        <ns2:rResEnviLoteDe xmlns:ns2="#{NS}"><ns2:dFecProc>#{timestamp}</ns2:dFecProc>
        <ns2:dCodRes>#{code}</ns2:dCodRes><ns2:dMsgRes>#{CGI.escapeHTML(message)}</ns2:dMsgRes>#{"<ns2:dProtConsLote>#{number}</ns2:dProtConsLote>" if number}
        </ns2:rResEnviLoteDe></env:Body></env:Envelope>
      XML
    end

    def batch_query_response(body)
      number = Nokogiri::XML(body).at_xpath("//*[local-name()='dProtConsLote']")&.text.to_i
      items = @batches[number]
      return batch_status_response("0360", "Número de lote inexistente") unless items

      batch_status_response("0362", "Procesamiento de lote concluido", items)
    end

    def batch_status_response(code, message, items = [])
      groups = items.map do |item|
        "<ns2:gResProcLote><ns2:id>#{item[:cdc]}</ns2:id><ns2:dEstRes>#{item[:state]}</ns2:dEstRes>" \
          "#{"<ns2:dProtAut>#{item[:protocol]}</ns2:dProtAut>" if item[:protocol]}" \
          "<ns2:gResProc><ns2:dCodRes>#{item[:code]}</ns2:dCodRes><ns2:dMsgRes>#{CGI.escapeHTML(item[:message])}</ns2:dMsgRes></ns2:gResProc></ns2:gResProcLote>"
      end
      Response.new(200, <<~XML)
        <env:Envelope xmlns:env="http://www.w3.org/2003/05/soap-envelope"><env:Header/><env:Body>
        <ns2:rResEnviConsLoteDe xmlns:ns2="#{NS}"><ns2:dFecProc>#{timestamp}</ns2:dFecProc>
        <ns2:dCodResLot>#{code}</ns2:dCodResLot><ns2:dMsgResLot>#{CGI.escapeHTML(message)}</ns2:dMsgResLot>#{groups.join}
        </ns2:rResEnviConsLoteDe></env:Body></env:Envelope>
      XML
    end

    def reception_response(cdc, state, code, message, protocol: nil)
      xml = <<~XML
        <env:Envelope xmlns:env="http://www.w3.org/2003/05/soap-envelope"><env:Header/><env:Body>
        <ns2:rRetEnviDe xmlns:ns2="#{NS}"><ns2:rProtDe>
        <ns2:Id>#{cdc}</ns2:Id><ns2:dFecProc>#{timestamp}</ns2:dFecProc>
        <ns2:dEstRes>#{state}</ns2:dEstRes>#{"<ns2:dProtAut>#{protocol}</ns2:dProtAut>" if protocol}
        <ns2:gResProc><ns2:dCodRes>#{code}</ns2:dCodRes><ns2:dMsgRes>#{CGI.escapeHTML(message)}</ns2:dMsgRes></ns2:gResProc>
        </ns2:rProtDe></ns2:rRetEnviDe></env:Body></env:Envelope>
      XML
      Response.new(200, xml)
    end

    def query_response(body)
      cdc = Nokogiri::XML(body).at_xpath("//*[local-name()='dCDC']")&.text
      known = @received[cdc]
      code, message, content = if known
        [ "0422", "CDC encontrado", "<xContenDE><rContDe><dProtAut>#{known[:protocol]}</dProtAut><dEstRes>#{known[:state]}</dEstRes></rContDe></xContenDE>" ]
      else
        [ "0420", "CDC inexistente", "" ]
      end
      Response.new(200, <<~XML)
        <env:Envelope xmlns:env="http://www.w3.org/2003/05/soap-envelope"><env:Header/><env:Body>
        <ns2:rEnviConsDeResponse xmlns:ns2="#{NS}"><ns2:dFecProc>#{timestamp}</ns2:dFecProc>
        <ns2:dCodRes>#{code}</ns2:dCodRes><ns2:dMsgRes>#{message}</ns2:dMsgRes>#{content}</ns2:rEnviConsDeResponse></env:Body></env:Envelope>
      XML
    end

    def extract_rde(body)
      node = Nokogiri::XML(body).at_xpath("//*[local-name()='xDE']/*[local-name()='rDE']")
      # Sin formato: reindentar cambiaría el contenido del DE y con él el DigestValue.
      node&.to_xml(save_with: Nokogiri::XML::Node::SaveOptions::AS_XML)
    end

    def cdc_of(body)
      Nokogiri::XML(body).at_xpath("//*[local-name()='rDE']/*[local-name()='DE']/@Id")&.value
    end
  end
end

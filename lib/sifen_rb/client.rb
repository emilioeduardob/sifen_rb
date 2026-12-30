# frozen_string_literal: true

require "nokogiri"
require "zip"
require "base64"
require "bigdecimal"

module SifenRb
  # Cliente de los web services síncronos de SIFEN: recepción de un DE (siRecepDE), recepción de
  # eventos (siRecepEvento) y consulta por CDC (siConsDE). Arma los mensajes SOAP 1.2 y traduce la
  # respuesta a un Result; no persiste
  # nada. El transporte (real o simulado) se inyecta.
  #
  # +setting+ es cualquier objeto con `endpoint(servicio)` y `credentials` (ver SifenRb::Setting).
  #
  # El manual (§9.1.3) y el XSD v150 difieren en dónde va <dEstRes>/<dProtAut> dentro de
  # <rProtDe>, así que la respuesta se lee de forma tolerante, sin depender de la posición.
  class Client
    # outcome: :approved, :approved_with_observations, :rejected, :retryable (no se pudo saber:
    # hay que reintentar), :found y :not_found (consulta).
    Result = Struct.new(:outcome, :code, :message, :protocol, :processed_at, :cdc, keyword_init: true) do
      def approved? = %i[approved approved_with_observations].include?(outcome)

      def to_h_for_storage = to_h.merge(processed_at: processed_at&.iso8601).compact
    end

    # Respuesta de un lote. outcome: :queued (recibido; batch_number es el número para consultarlo),
    # :processing, :processed (items trae el Result de cada DE, con su cdc), :unknown (SIFEN no conoce
    # el número de lote) o :retryable (no se pudo saber).
    BatchResult = Struct.new(:outcome, :code, :message, :batch_number, :items, keyword_init: true)

    # Consulta de RUC (siConsRUC). outcome: :found, :not_found o :unavailable (SIFEN no respondió o no
    # permite la consulta: no se sabe si el RUC existe). Con :found trae la razón social y el estado.
    RucResult = Struct.new(:outcome, :code, :message, :ruc, :name, :status_code, :status, :electronic_invoicing, keyword_init: true)
    RUC_FOUND_CODE = "0502"
    RUC_NOT_FOUND_CODE = "0500"

    BATCH_MAX = 50
    ZIP_ENTRY = "lote.xml"
    BATCH_PROCESSING_CODE = "0361"
    BATCH_PROCESSED_CODE = "0362"
    BATCH_UNKNOWN_CODE = "0360"

    SOAP = "http://www.w3.org/2003/05/soap-envelope"
    # SIFEN responde 0161/0162 cuando el servidor está ocupado o caído: no es un rechazo del DE.
    RETRYABLE_CODES = %w[0161 0162].freeze

    def initialize(setting, transport: Transport)
      @setting = setting
      @transport = transport
    end

    def receive(signed_xml)
      body = "<rEnviDe xmlns=\"#{XML_NAMESPACE}\"><dId>#{control_id}</dId><xDE>#{strip_declaration(signed_xml)}</xDE></rEnviDe>"
      post(@setting.endpoint(:reception), body) { |response| parse_reception(response) }
    end

    def query(cdc)
      body = "<rEnviConsDeRequest xmlns=\"#{XML_NAMESPACE}\"><dId>#{control_id}</dId><dCDC>#{cdc}</dCDC></rEnviConsDeRequest>"
      post(@setting.endpoint(:query), body) { |response| parse_query(response) }
    end

    # Envía hasta BATCH_MAX DE firmados (del mismo tipo) en un lote asíncrono: un zip con <rLoteDE>
    # en Base64 (manual v150 §9.2). SIFEN solo acusa recibo y devuelve el número de lote.
    def receive_batch(signed_xmls)
      raise ArgumentError, "Un lote lleva entre 1 y #{BATCH_MAX} documentos" unless (1..BATCH_MAX).cover?(signed_xmls.size)

      body = "<rEnvioLote xmlns=\"#{XML_NAMESPACE}\"><dId>#{control_id}</dId><xDE>#{zip_batch(signed_xmls)}</xDE></rEnvioLote>"
      post(@setting.endpoint(:batch_reception), body, failure: method(:batch_retryable)) { |response| parse_batch_reception(response) }
    end

    def query_batch(batch_number)
      body = "<rEnviConsLoteDe xmlns=\"#{XML_NAMESPACE}\"><dId>#{control_id}</dId><dProtConsLote>#{batch_number}</dProtConsLote></rEnviConsLoteDe>"
      post(@setting.endpoint(:batch_query), body, failure: method(:batch_retryable)) { |response| parse_batch_query(response) }
    end

    # Consulta un RUC (sin dígito verificador) en el servicio de consulta de RUC. Los códigos y los
    # campos de <xContRUC> son los del manual v150; no se probaron contra SIFEN real.
    def query_ruc(ruc)
      body = "<rEnviConsRUC xmlns=\"#{XML_NAMESPACE}\"><dId>#{control_id}</dId><dRUCCons>#{ruc}</dRUCCons></rEnviConsRUC>"
      post(@setting.endpoint(:ruc_query), body, failure: method(:ruc_unavailable)) { |response| parse_ruc(response) }
    end

    # Registra un evento (cancelación) ya firmado: `signed_xml` es el <gGroupGesEve>.
    def send_event(signed_xml)
      body = "<rEnviEventoDe xmlns=\"#{XML_NAMESPACE}\"><dId>#{control_id}</dId><dEvReg>#{strip_declaration(signed_xml)}</dEvReg></rEnviEventoDe>"
      post(@setting.endpoint(:events), body) { |response| parse_event(response) }
    end

    private

    # +failure+ arma el resultado cuando no hay respuesta utilizable (red, HTTP distinto de 200, credenciales).
    def post(url, body, failure: method(:retryable), &parser)
      envelope = "<?xml version=\"1.0\" encoding=\"UTF-8\"?><env:Envelope xmlns:env=\"#{SOAP}\"><env:Header/><env:Body>#{body}</env:Body></env:Envelope>"
      response = @transport.post(url, envelope, @setting.credentials)
      return failure.call("SIFEN respondió HTTP #{response.code}") unless response.code.to_i == 200

      parser.call(response)
    rescue Transport::Error, Credentials::Missing, Certificate::Error => e
      failure.call(e.message)
    end

    def parse_reception(response)
      document = Nokogiri::XML(response.body)
      protocol = document.at_xpath("//*[local-name()='rProtDe']")
      return retryable(soap_fault(document) || "Respuesta de SIFEN no reconocida") unless protocol

      state = text(protocol, "dEstRes").to_s
      results = protocol.xpath(".//*[local-name()='gResProc']").map { |node| [ text(node, "dCodRes"), text(node, "dMsgRes") ] }
      code, message = results.first
      detail = results.map { |c, m| "#{c} — #{m}" }.first(5).join(" | ").then { |v| Util.presence(v) }

      Result.new(outcome: reception_outcome(state, code), code: code, message: detail, protocol: text(protocol, "dProtAut"),
                 processed_at: parse_time(text(protocol, "dFecProc")))
    end

    def zip_batch(signed_xmls)
      lote = "<rLoteDE xmlns=\"#{XML_NAMESPACE}\">#{signed_xmls.map { |xml| strip_declaration(xml) }.join}</rLoteDE>"
      buffer = Zip::OutputStream.write_buffer do |zip|
        zip.put_next_entry(ZIP_ENTRY)
        zip.write(lote)
      end
      Base64.strict_encode64(buffer.string)
    end

    def parse_batch_reception(response)
      document = Nokogiri::XML(response.body)
      root = document.at_xpath("//*[local-name()='rResEnviLoteDe']")
      return batch_retryable(soap_fault(document) || "Respuesta de SIFEN no reconocida") unless root

      number = text(root, "dProtConsLote")
      detail = [ text(root, "dCodRes"), text(root, "dMsgRes") ].compact.join(" — ").then { |v| Util.presence(v) }
      BatchResult.new(outcome: number ? :queued : :retryable, code: text(root, "dCodRes"), message: detail, batch_number: number)
    end

    def parse_batch_query(response)
      document = Nokogiri::XML(response.body)
      root = document.at_xpath("//*[local-name()='rResEnviConsLoteDe']")
      return batch_retryable(soap_fault(document) || "Respuesta de SIFEN no reconocida") unless root

      code = text(root, "dCodResLot")
      items = root.xpath(".//*[local-name()='gResProcLote']").map { |node| batch_item(node) }
      outcome =
        case code
        when BATCH_PROCESSING_CODE then :processing
        when BATCH_PROCESSED_CODE then :processed
        when BATCH_UNKNOWN_CODE then :unknown
        else items.any? ? :processed : :retryable
        end
      BatchResult.new(outcome: outcome, code: code, message: text(root, "dMsgResLot"), items: items)
    end

    def batch_item(node)
      results = node.xpath(".//*[local-name()='gResProc']").map { |n| [ text(n, "dCodRes"), text(n, "dMsgRes") ] }
      code, = results.first
      detail = results.map { |c, m| "#{c} — #{m}" }.first(5).join(" | ").then { |v| Util.presence(v) }
      Result.new(cdc: text(node, "id"), outcome: reception_outcome(text(node, "dEstRes").to_s, code), code: code, message: detail,
                 protocol: text(node, "dProtAut"))
    end

    def batch_retryable(message) = BatchResult.new(outcome: :retryable, message: message)

    def parse_event(response)
      document = Nokogiri::XML(response.body)
      group = document.at_xpath("//*[local-name()='gResProcEVe']")
      return retryable(soap_fault(document) || "Respuesta de SIFEN no reconocida") unless group

      state = text(group, "dEstRes").to_s
      results = group.xpath(".//*[local-name()='gResProc']").map { |node| [ text(node, "dCodRes"), text(node, "dMsgRes") ] }
      code, = results.first
      detail = results.map { |c, m| "#{c} — #{m}" }.first(5).join(" | ").then { |v| Util.presence(v) }
      Result.new(outcome: event_outcome(state, code), code: code, message: detail, protocol: text(group, "dProtAut"),
                 processed_at: parse_time(text(document, "dFecProc")))
    end

    def event_outcome(state, code)
      return :approved if state.match?(/aprobado/i)
      return :retryable if RETRYABLE_CODES.include?(code)

      state.match?(/rechazado/i) ? :rejected : :retryable
    end

    def reception_outcome(state, code)
      case state
      when /aprobado con observaci/i then :approved_with_observations
      when /aprobado/i then :approved
      when /rechazado/i then RETRYABLE_CODES.include?(code) ? :retryable : :rejected
      else code == "0260" ? :approved : :retryable
      end
    end

    def parse_query(response)
      document = Nokogiri::XML(response.body)
      root = document.at_xpath("//*[local-name()='rEnviConsDeResponse' or local-name()='rResEnviConsDe']")
      return retryable(soap_fault(document) || "Respuesta de SIFEN no reconocida") unless root

      code = text(root, "dCodRes")
      outcome = { "0422" => :found, "0420" => :not_found }.fetch(code, :retryable)
      Result.new(outcome: outcome, code: code, message: text(root, "dMsgRes"), protocol: text(root, "dProtAut"),
                 processed_at: parse_time(text(root, "dFecProc")))
    end

    def parse_ruc(response)
      document = Nokogiri::XML(response.body)
      root = document.at_xpath("//*[local-name()='rResEnviConsRUC']")
      return ruc_unavailable(soap_fault(document) || "Respuesta de SIFEN no reconocida") unless root

      code = text(root, "dCodRes")
      message = text(root, "dMsgRes")
      case code
      when RUC_FOUND_CODE
        RucResult.new(outcome: :found, code: code, message: message, ruc: text(root, "dRUCCons"), name: text(root, "dRazCons"),
                      status_code: text(root, "dCodEstCons"), status: text(root, "dDesEstCons"),
                      electronic_invoicing: text(root, "dRUCFactElec") == "S")
      when RUC_NOT_FOUND_CODE then RucResult.new(outcome: :not_found, code: code, message: message)
      else RucResult.new(outcome: :unavailable, code: code, message: message || "SIFEN no permitió la consulta (#{code})")
      end
    end

    def ruc_unavailable(message) = RucResult.new(outcome: :unavailable, message: message)

    def retryable(message) = Result.new(outcome: :retryable, message: message)

    def text(node, name) = node.at_xpath(".//*[local-name()='#{name}']")&.text&.strip.then { |v| Util.presence(v) }

    def soap_fault(document) = document.at_xpath("//*[local-name()='Fault']")&.text&.then { |t| Util.squish(t) }.then { |v| Util.presence(v) }

    def parse_time(value) = SifenRb.parse_time(value)

    def strip_declaration(xml) = xml.sub(/\A\s*<\?xml[^>]*\?>/, "").strip

    # Identificador de control del envío: número creciente de hasta 15 dígitos.
    def control_id = (Time.now.to_f * 1000).to_i
  end
end

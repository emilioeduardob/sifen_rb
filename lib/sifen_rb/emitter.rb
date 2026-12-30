# frozen_string_literal: true

require "cgi"

module SifenRb
  # Arma, firma y valida lo que se envía a SIFEN con las credenciales de un emisor. No transmite
  # ni guarda nada.
  class Emitter
    # xml_signed es el <rDE> completo (firma y QR), listo para transmitir.
    Issued = ::Data.define(:cdc, :security_code, :xml_unsigned, :xml_signed, :qr_url)
    SignedEvent = ::Data.define(:xml_unsigned, :xml_signed)

    # +setting+: SifenRb::Setting (o cualquier objeto con la misma interfaz).
    def initialize(setting)
      @setting = setting
    end

    # +document+: SifenRb::Document. Pasar +security_code+ para volver a generar un comprobante
    # con el mismo CDC.
    def issue(document, security_code: nil, signed_at: Time.now)
      security_code ||= Cdc.generate_security_code(number: document.number)
      cdc = cdc_for(document, security_code)
      builder = document.credit_note ? CreditNoteXml : InvoiceXml
      unsigned = builder.build(document: document, test: test?, cdc: cdc, security_code: security_code, signed_at: signed_at)

      signed = signer.sign(unsigned)
      signature_errors = SignatureVerifier.errors(signed.xml)
      raise Error, "La firma generada no verifica: #{signature_errors.first}" if signature_errors.any?

      url = qr_url(document, cdc, signed.digest_value)
      final = signed.xml.sub(%r{</rDE>\s*\z}, "<gCamFuFD><dCarQR>#{CGI.escapeHTML(url)}</dCarQR></gCamFuFD></rDE>")
      ensure_valid(final, SchemaValidator::SCHEMA_PATH, "El XML")

      Issued.new(cdc: cdc, security_code: security_code, xml_unsigned: unsigned, xml_signed: final, qr_url: url)
    end

    # Evento de cancelación de un DE aprobado. +event_id+ (1 a 9999999999) no debe repetirse.
    def cancellation(event_id:, cdc:, reason:, signed_at: Time.now)
      event(CancellationXml.build(event_id: event_id, cdc: cdc, reason: reason, signed_at: signed_at))
    end

    # Evento de inutilización de un rango de números. +invalidation+ responde a `event_id`,
    # `timbrado_number`, `number_from`, `number_to`, `document_type` (iTiDE), `reason` y `series`.
    def invalidation(invalidation, establishment:, expedition_point:, signed_at: Time.now)
      event(InvalidationXml.build(invalidation: invalidation, establishment: establishment,
                                  expedition_point: expedition_point, signed_at: signed_at))
    end

    private

    def event(unsigned)
      signed = signer.sign(unsigned).xml
      ensure_valid(signed, SchemaValidator::EVENT_SCHEMA_PATH, "El evento")
      SignedEvent.new(xml_unsigned: unsigned, xml_signed: signed)
    end

    def signer = Signer.for(@setting.credentials)

    def test? = @setting.environment.to_s == "test"

    def cdc_for(document, security_code)
      issuer = document.issuer
      Cdc.build(document_type: document.type, ruc: issuer.ruc, ruc_check_digit: issuer.ruc_check_digit,
                establishment: document.establishment, expedition_point: document.expedition_point, number: document.number,
                taxpayer_type: issuer.taxpayer_type, date: SifenRb.local(document.emitted_at).to_date,
                security_code: security_code)
    rescue ArgumentError => e
      raise Error, "No se puede armar el CDC: #{e.message}"
    end

    def qr_url(document, cdc, digest_value)
      totals = document.lines.totals
      Qr.url(environment: @setting.environment, cdc: cdc, issued_at: SifenRb.local(document.emitted_at), total: totals.general,
             vat_total: totals.vat, items_count: document.lines.lines.size, digest_value: digest_value,
             csc_id: @setting.csc_id, csc: @setting.csc, receiver: document.receiver.qr_identification)
    end

    def ensure_valid(xml, schema_path, subject)
      errors = SchemaValidator.errors(xml, schema_path: schema_path)
      raise Error, "#{subject} no cumple el esquema de SIFEN: #{errors.first(3).join(' | ')}" if errors.any?
    end
  end
end

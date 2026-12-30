# frozen_string_literal: true

require "securerandom"

module SifenRb
  module Document
    class Base
      attr_reader :timbrado_number,
                  :timbrado_start_date,
                  :establishment,
                  :expedition_point,
                  :document_number,
                  :issue_date,
                  :currency,
                  :emisor,
                  :receptor,
                  :items,
                  :condicion_pago,
                  :payment_method,
                  :due_date,
                  :tipo_emision,
                  :tipo_transaccion,
                  :issue_time

      def initialize(
        timbrado_number:,
        timbrado_start_date:,
        establishment:,
        expedition_point:,
        document_number:,
        issue_date:,
        currency: "PYG",
        emisor:,
        receptor:,
        items:,
        condicion_pago: :contado,
        payment_method: :efectivo,
        due_date: nil,
        tipo_emision: 1,
        tipo_transaccion: 1,
        security_code: nil,
        issue_time: nil
      )
        @timbrado_number = timbrado_number
        @timbrado_start_date = timbrado_start_date
        @establishment = establishment
        @expedition_point = expedition_point
        @document_number = document_number
        @issue_date = issue_date
        @currency = currency
        @emisor = emisor
        @receptor = receptor
        @items = items
        @condicion_pago = condicion_pago.to_sym
        @payment_method = payment_method.to_sym
        @due_date = due_date
        @tipo_emision = tipo_emision
        @tipo_transaccion = tipo_transaccion
        @security_code = security_code
        @issue_time = issue_time
      end

      # dCodSeg: random, unrelated to the document or the issuer, and the same one in
      # the CDC and in the XML, so it is generated once per document.
      def security_code
        @security_code ||= loop do
          code = format("%09d", SecureRandom.random_number(1..999_999_999))
          break code unless code.to_i == document_number.to_i
        end
      end

      # Emission date and time (dFeEmiDE). The date is issue_date, the same one in the
      # CDC; the time of day comes from issue_time.
      def issued_at
        @issued_at ||= begin
          clock = [issue_time, issue_date].find { |t| t.respond_to?(:hour) } || Time.now
          Time.new(issue_date.year, issue_date.month, issue_date.day, clock.hour, clock.min, clock.sec)
        end
      end

      # Signature date and time (dFecFirma): now, in the time zone of issue_time.
      def signed_at
        now = Time.now
        issue_time.respond_to?(:utc_offset) ? now.getlocal(issue_time.utc_offset) : now
      end

      def tipo_documento
        raise(NotImplementedError)
      end

      def d_des_ti_de
        raise(NotImplementedError)
      end

      def item_objects
        @item_objects ||= begin
          items.each_with_index.map do |h, idx|
            Sections::Item.new(
              line_number: idx + 1,
              description: h.fetch(:description),
              quantity: h.fetch(:quantity),
              unit: h.fetch(:unit),
              unit_price: h.fetch(:unit_price),
              iva_rate: h.fetch(:iva_rate),
              tax_type: h.fetch(:tax_type)
            )
          end
        end
      end

      def totals
        @totals ||= Sections::Totales.from_items(item_objects)
      end

      # csc_key is no longer part of the CDC; still accepted so callers keep working.
      def build_cdc(csc_key: nil, ruc: emisor.fetch(:ruc))
        CdcGenerator.new(
          tipo_documento: tipo_documento,
          ruc: ruc,
          establishment_number: establishment,
          point_number: expedition_point,
          document_number: document_number,
          tipo_contribuyente: emisor.fetch(:tipo_contribuyente),
          issue_date: issued_at,
          tipo_emision: tipo_emision,
          security_code: security_code
        ).call
      end

      def to_xml(csc_key: nil)
        key = csc_key || SifenRb.configuration.csc_key
        raise(ConfigurationError, "csc_key is required to build CDC/XML") if key.nil? || (key.respond_to?(:empty?) && key.empty?)

        XmlBuilder.new(self, csc_key: key).unsigned_rde_xml
      end
    end
  end
end

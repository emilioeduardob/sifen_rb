# frozen_string_literal: true

module SifenRb
  module Kude
    # Representación gráfica (KuDE) de un documento electrónico para ticket de 80 mm. Arma las
    # líneas lógicas a partir del documento ya firmado; cómo se imprimen (ESC/POS o texto) lo
    # decide el renderer. Los datos salen del mismo origen que el XML (Lines, Receiver,
    # timbrado), así que lo impreso coincide con lo que se envía a SIFEN.
    class Ticket
      WIDTH = 48
      Entry = Struct.new(:kind, :text, :align, :bold, keyword_init: true)

      LEGEND = "Si su documento electrónico presenta algún error, solicitar la modificación dentro de las 72 horas " \
               "siguientes a la emisión del comprobante."
      NAMELESS_LEGEND = "Por disposición de la DNIT en los comprobantes innominados (SIN NOMBRE) no se permite " \
                        "realizar notas de crédito, por lo que sugerimos mencionar el número de CI o RUC por cada compra."
      TEST_LEGEND = "DOCUMENTO DE PRUEBA - SIN VALOR FISCAL"

      # Datos del encabezado, tal como se quieren imprimir.
      Header = ::Data.define(:name, :full_ruc, :trade_name, :address, :branch_name, :branch_address, :phone) do
        def initialize(trade_name: nil, address: nil, branch_name: nil, branch_address: nil, phone: nil, **attributes) = super
      end

      # Lo que imprime el ticket. +number+ y +associated_number+ son "001-001-0000001"; +timbrado+ es un
      # SifenRb::Timbrado o nil; +condition+ es Cash o Credit (nil en una nota de crédito);
      # +receiver+ y +lines+ son los mismos con los que se armó el XML; +client_document+ se imprime para
      # un comprador del exterior.
      Data = ::Data.define(:header, :environment, :cdc, :qr_url, :xml, :number, :receiver, :lines, :timbrado, :condition,
                           :credit_note, :associated_number, :reason_description, :export_rows, :client_document) do
        def initialize(timbrado: nil, condition: nil, credit_note: false, associated_number: nil, reason_description: nil,
                       export_rows: nil, client_document: nil, **attributes)
          super
        end
      end

      attr_reader :entries

      # Solo se imprime un documento ya firmado.
      def self.available?(cdc:, qr_url:, xml:) = [ cdc, qr_url, xml ].none? { |value| Util.blank?(value) }

      def initialize(data, width: WIDTH)
        unless self.class.available?(cdc: data.cdc, qr_url: data.qr_url, xml: data.xml)
          raise Error, "El documento electrónico no está firmado: no hay KuDE para imprimir"
        end

        @data = data
        @width = width
        @entries = []
        build
      end

      # Número del comprobante (establecimiento-punto-número), como se imprime.
      def document_number = @data.number

      def to_text = @entries.map { |e| e.kind == :qr ? "[QR #{e.text.size} caracteres]" : aligned(e) }.join("\n")

      private

      def build
        header
        rule
        title
        rule
        client
        rule
        items
        rule
        totals
        rule
        export_block
        footer
      end

      def header
        h = @data.header
        center("#{h.name} - RUC #{h.full_ruc}", bold: true)
        center(h.trade_name) if Util.presence(h.trade_name)
        center(h.address) if Util.presence(h.address)
        center("Suc. #{h.branch_name}") if Util.presence(h.branch_name)
        center(h.branch_address) if Util.presence(h.branch_address)
        center("Tel. #{h.phone}") if Util.presence(h.phone)
      end

      def title
        timbrado = @data.timbrado
        if timbrado
          validity = "Vig. desde: #{date(timbrado.valid_from)}#{" hasta: #{date(timbrado.valid_to)}" if timbrado.valid_to}"
          center("Timbrado N° #{timbrado.number}")
          center(validity)
        end
        center(@data.credit_note ? "NOTA DE CRÉDITO ELECTRÓNICA" : "FACTURA ELECTRÓNICA", bold: true)
        center("(exportación)", bold: true) if export_invoice?
        center(@data.condition.is_a?(Credit) ? "CRÉDITO" : "CONTADO") unless @data.credit_note
        center(TEST_LEGEND, bold: true) if @data.environment == "test"
        text("Nro.: #{@data.number}")
        text("Fecha: #{emitted_at.strftime('%d/%m/%Y %H:%M:%S')}   Moneda: Gs.")
        text("Factura asociada: #{@data.associated_number}") if @data.credit_note
        text("Motivo: #{@data.reason_description}") if @data.credit_note
      end

      def client
        receiver = @data.receiver
        text("Cliente: #{receiver.name}")
        return foreign_client(receiver) if receiver.foreign?

        identification = receiver.contributor? ? "#{receiver.ruc}-#{receiver.check_digit}" : receiver.document_number
        text("RUC/CI: #{identification}") unless receiver.nameless?
      end

      # El documento del comprador extranjero no viaja en el XML (B2F), pero se imprime si se cargó.
      def foreign_client(receiver)
        text("Documento: #{@data.client_document}") if Util.presence(@data.client_document)
        text("Dirección: #{receiver.address}")
        text("País: #{receiver.country_name}")
      end

      def export_invoice? = !@data.export_rows.nil? && !@data.credit_note

      # NT 007: los datos de dInfoFisc se imprimen en el KuDE de la factura de exportación.
      def export_block
        return unless export_invoice?

        @data.export_rows.each { |label, value| text("#{label}: #{value}") }
        rule
      end

      def items
        raw(columns("Código", "Precio", "Subtotal", "IVA"))
        rule
        lines.lines.each do |line|
          description(line)
          raw(columns(line.code, money(line.unit_price), money(line.net), rate_label(line.vat_rate)))
          raw("  Dto. #{money(line.discount)}") if line.discount.positive?
        end
      end

      # La descripción se imprime completa; la cantidad va en el primer renglón.
      def description(line)
        first, *rest = wrap(line.description, @width - 8)
        raw("#{first.to_s.ljust(@width - 8)}#{Amount.format(line.quantity).rjust(8)}")
        rest.each { |row| raw(row) }
      end

      def totals
        t = lines.totals
        amount("Total Exentas", t.exempt) if t.exempt.positive?
        amount("Total Gravadas 5%", t.sub5) if t.sub5.positive?
        amount("Total Gravadas 10%", t.sub10) if t.sub10.positive?
        amount("Total descuentos", t.discount) if t.discount.positive?
        amount("TOTAL A PAGAR", t.general, bold: true)
        amount("Liquidación IVA 5%", t.iva5) if t.sub5.positive?
        amount("Liquidación IVA 10%", t.iva10) if t.sub10.positive?
        amount("Total IVA", t.vat)
        text("SON GUARANÍES: #{NumberToWords.number_to_words(t.general.round(0).to_i).upcase}")
        payment
      end

      # Condición de operación, igual que en el XML (gCamCond): contado en efectivo o crédito a plazo.
      def payment
        return if @data.credit_note

        if @data.condition.is_a?(Credit)
          text("Condición: Crédito - Plazo #{@data.condition.term_days} días")
        else
          text("Condición: Contado - Efectivo")
        end
      end

      def footer
        center("Consulte la validez de este documento electrónico con el CDC impreso abajo en:")
        center(Endpoints.verification_url(@data.environment))
        @entries << Entry.new(kind: :qr, text: @data.qr_url, align: :center)
        center("CDC:", bold: true)
        grouped_cdc.each { |row| center(row) }
        blank
        center(LEGEND)
        center(NAMELESS_LEGEND) if !@data.credit_note && @data.receiver.nameless?
      end

      # CDC en grupos de 4 dígitos, como pide el KuDE, repartido en filas que caben en el ticket.
      def grouped_cdc
        Cdc.groups(@data.cdc).each_slice((@width + 1) / 5).map { |groups| groups.join(" ") }
      end

      def lines = @data.lines

      # Fecha de emisión que viaja en el XML (dFeEmiDE), en hora de Paraguay.
      def emitted_at
        @emitted_at ||= begin
          node = Nokogiri::XML(@data.xml).at_xpath("//s:dFeEmiDE", "s" => XML_NAMESPACE)
          DateTime.strptime(node.text, "%Y-%m-%dT%H:%M:%S")
        end
      end

      def columns(code, price, subtotal, vat)
        "#{code.to_s[0, 14].ljust(14)}#{price.rjust(10)}#{subtotal.rjust(14)}#{vat.rjust(@width - 38)}"
      end

      def amount(label, value, bold: false)
        @entries << Entry.new(kind: :text, text: "#{label.ljust(@width - 16)}#{money(value).rjust(16)}", align: :left, bold: bold)
      end

      def rate_label(rate) = rate.zero? ? "Exenta" : "#{rate}%"

      def money(value) = value.round(0).to_i.to_s.reverse.scan(/\d{1,3}/).join(".").reverse

      def date(value) = value.strftime("%d/%m/%Y")

      def rule = @entries << Entry.new(kind: :rule, text: "-" * @width, align: :left)

      def blank = @entries << Entry.new(kind: :text, text: "", align: :left)

      # Renglón ya armado en columnas: no se normalizan los espacios ni se parte.
      def raw(value) = @entries << Entry.new(kind: :text, text: value, align: :left, bold: false)

      def text(value, bold: false) = wrap(value).each { |row| @entries << Entry.new(kind: :text, text: row, align: :left, bold: bold) }

      def center(value, bold: false)
        wrap(value).each { |row| @entries << Entry.new(kind: :text, text: row, align: :center, bold: bold) }
      end

      # Las palabras más largas que el renglón se parten.
      def wrap(value, width = @width)
        value.to_s.gsub(/\s+/, " ").strip.scan(/\S.{0,#{width - 1}}(?=\s|\z)|\S{1,#{width}}/).map(&:strip)
      end

      def aligned(entry) = entry.align == :center ? entry.text.center(@width).rstrip : entry.text
    end
  end
end

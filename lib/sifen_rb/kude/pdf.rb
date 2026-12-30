# frozen_string_literal: true

require "prawn"
require "rqrcode"
require "stringio"
require "sifen_rb"

module SifenRb
  module Kude
    # KuDE en PDF de ancho 80 mm (rollo), para enviarlo por correo. Usa las mismas líneas que el
    # ticket térmico (Ticket#entries), en una fuente monoespaciada de 48 columnas, y dibuja el QR
    # como imagen. El alto de la página se ajusta al contenido.
    class Pdf
      PAGE_WIDTH = 226 # 80 mm en puntos
      MARGIN = 6
      FONT_SIZE = 6.8
      LEADING = 2
      QR_SIZE = 110
      QR_PADDING = 6

      def self.render(ticket) = new(ticket).render

      def initialize(ticket)
        @entries = ticket.entries
      end

      def render
        pdf = Prawn::Document.new(page_size: [ PAGE_WIDTH, page_height ], margin: MARGIN, info: { Title: "KuDE" })
        pdf.font("Courier", size: FONT_SIZE)
        @entries.each { |entry| draw(pdf, entry) }
        pdf.render
      end

      private

      def draw(pdf, entry)
        case entry.kind
        when :qr then qr(pdf, entry.text)
        when :rule then pdf.text(entry.text, leading: LEADING)
        else line(pdf, entry)
        end
      end

      def line(pdf, entry)
        # Courier no trae las tildes en WinAnsi sobrantes; el texto ya va en Windows-1252 compatible.
        text = entry.text.empty? ? " " : entry.text
        pdf.text(text, align: entry.align == :center ? :center : :left, style: entry.bold ? :bold : :normal, leading: LEADING)
      end

      def qr(pdf, url)
        png = RQRCode::QRCode.new(url, level: :m).as_png(size: 330, border_modules: 0, fill: "white", color: "black")
        pdf.move_down(QR_PADDING)
        pdf.image(StringIO.new(png.to_s), width: QR_SIZE, position: :center)
        pdf.move_down(QR_PADDING)
      end

      def page_height
        text_lines = @entries.reject { |entry| entry.kind == :qr }.size
        qr = @entries.count { |entry| entry.kind == :qr }
        (text_lines * (FONT_SIZE * 1.2 + LEADING)) + (qr * (QR_SIZE + 2 * QR_PADDING)) + (2 * MARGIN) + 12
      end
    end
  end
end

# frozen_string_literal: true

module SifenRb
  module Kude
    # Convierte un Ticket en bytes ESC/POS para una térmica Epson (probado en papel: TM-T20III,
    # 80 mm, 48 columnas en fuente A). El QR sale con los comandos nativos (GS ( k), sin imagen.
    class EscPos
      ESC = "\x1B".b
      GS = "\x1D".b
      CODE_PAGE = 19 # PC858 (Euro): incluye tildes y ñ
      QR_MODULE_SIZE = 6
      QR_ERROR_LEVEL = 49 # "M" (15 %)

      def self.render(ticket) = new(ticket).render

      def initialize(ticket)
        @ticket = ticket
      end

      def render
        out = "#{ESC}@#{ESC}t#{CODE_PAGE.chr}".b
        @ticket.entries.each { |entry| out << line(entry) }
        out << "\n\n\n".b << "#{GS}V\x42\x03".b # avanza y corta (parcial)
        out
      end

      private

      def line(entry)
        return qr(entry.text) if entry.kind == :qr

        out = +"".b
        out << "#{ESC}a#{entry.align == :center ? 1 : 0.chr}".b
        out << "#{ESC}E\x01".b if entry.bold
        out << encode(entry.text) << "\n".b
        out << "#{ESC}E\x00".b if entry.bold
        out
      end

      def encode(text) = text.encode("IBM850", invalid: :replace, undef: :replace, replace: "?").b

      def qr(data)
        raise Error, "El QR es demasiado largo para imprimirse" if data.bytesize > 700

        store = data.bytesize + 3
        out = +"#{ESC}a\x01".b
        out << "#{GS}(k\x04\x00\x31\x41\x32\x00".b                                  # modelo 2
        out << "#{GS}(k\x03\x00\x31\x43".b << QR_MODULE_SIZE.chr.b                     # tamaño del módulo
        out << "#{GS}(k\x03\x00\x31\x45".b << QR_ERROR_LEVEL.chr.b                     # corrección de errores
        out << "#{GS}(k".b << [ store ].pack("v") << "\x31\x50\x30".b << data.b        # datos
        out << "#{GS}(k\x03\x00\x31\x51\x30".b                                         # imprimir
        out << "\n".b
      end
    end
  end
end

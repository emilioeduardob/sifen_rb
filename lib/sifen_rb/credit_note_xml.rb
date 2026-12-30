# frozen_string_literal: true

module SifenRb
  # XML de una nota de crédito electrónica (iTiDE 5): igual que la factura, pero en lugar de la
  # presencia y la condición de la operación lleva el motivo de emisión (gCamNCDE) y, al final del
  # DE, el documento asociado (gCamDEAsoc): la factura que se acredita, como documento electrónico
  # (por su CDC) o, si es anterior a SIFEN, como documento impreso.
  class CreditNoteXml < InvoiceXml
    ELECTRONIC = 1
    PRINTED = 2
    PRINTED_INVOICE = 1

    private

    def document_type_code = 5
    def document_type_description = "Nota de crédito electrónica"
    def fiscal_info = nil
    # El tipo de transacción es solo de facturas y autofacturas (SIFEN rechaza con 1216).
    def transaction_type(xml) = nil

    def type_data(xml)
      xml.gDtipDE do
        xml.gCamNCDE do
          xml.iMotEmi @document.credit_note.reason_code
          xml.dDesMotEmi @document.credit_note.reason_description
        end
        @document.lines.lines.each_with_index { |line, index| item(xml, line, index) }
      end
    end

    def associated_documents(xml)
      reference = @document.credit_note.reference
      xml.gCamDEAsoc do
        case reference
        when ElectronicReference then electronic_reference(xml, reference)
        else printed_reference(xml, reference)
        end
      end
    end

    def electronic_reference(xml, reference)
      xml.iTipDocAso ELECTRONIC
      xml.dDesTipDocAso "Electrónico"
      xml.dCdCDERef reference.cdc
    end

    def printed_reference(xml, reference)
      timbrado = reference.timbrado_number.to_s
      raise Error, "Falta el timbrado de las facturas impresas (8 dígitos)" unless timbrado.match?(/\A\d{8}\z/)

      xml.iTipDocAso PRINTED
      xml.dDesTipDocAso "Impreso"
      xml.dNTimDI timbrado
      xml.dEstDocAso reference.establishment
      xml.dPExpDocAso reference.expedition_point
      xml.dNumDocAso Cdc.document_number(reference.number)
      xml.iTipoDocAso PRINTED_INVOICE
      xml.dDTipoDocAso "Factura"
      xml.dFecEmiDI reference.date.iso8601
    end
  end
end

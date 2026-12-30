# frozen_string_literal: true

require "nokogiri"

module SifenRb
  # XML de una factura electrónica (iTiDE 1) sin firmar ni <gCamFuFD>: <rDE> con <dVerFor> y
  # <DE>. Sigue el orden del XSD v150 (DE_v150.xsd); el firmador agrega la <Signature> y el
  # emisor del documento agrega el QR después. Todos los textos van escapados por Nokogiri.
  class InvoiceXml
    VERSION = "150"
    XSI = "http://www.w3.org/2001/XMLSchema-instance"
    TIME_FORMAT = "%Y-%m-%dT%H:%M:%S"
    TEST_LABEL = "DOCUMENTO ELECTRÓNICO SIN VALOR COMERCIAL NI FISCAL - GENERADO EN AMBIENTE DE PRUEBA"
    UNIT_CODE = 77
    UNIT_DESCRIPTION = "UNI"
    CURRENCY = "PYG"
    CURRENCY_DESCRIPTION = "Guarani"

    Context = Struct.new(:document, :test, :cdc, :security_code, :signed_at, keyword_init: true)

    # +document+ es un SifenRb::Document; +test+ indica el ambiente de pruebas.
    def self.build(**context) = new(Context.new(**context)).to_xml

    def initialize(context)
      @c = context
      @document = context.document
      @totals = @document.lines.totals
    end

    def to_xml
      Nokogiri::XML::Builder.new(encoding: "UTF-8") { |xml|
        xml.rDE("xmlns" => XML_NAMESPACE, "xmlns:xsi" => XSI, "xsi:schemaLocation" => "#{XML_NAMESPACE} siRecepDE_v150.xsd") do
          xml.dVerFor VERSION
          xml.DE("Id" => @c.cdc) do
            header(xml)
            general_data(xml)
            type_data(xml)
            totals(xml)
            associated_documents(xml)
          end
        end
      }.to_xml(save_with: Nokogiri::XML::Node::SaveOptions::AS_XML)
    end

    private

    # Lo que cambia según la clase de documento (ver CreditNoteXml).
    def document_type_code = 1
    def document_type_description = "Factura electrónica"
    def associated_documents(xml) = nil

    def transaction_type(xml)
      xml.iTipTra 1
      xml.dDesTipTra "Venta de mercadería"
    end

    # NT 007: en una factura de exportación, los datos de la operación.
    def fiscal_info = Util.presence(@document.export_info)

    def header(xml)
      xml.dDVId @c.cdc[-1]
      xml.dFecFirma time(@c.signed_at)
      xml.dSisFact 1
      xml.gOpeDE do
        xml.iTipEmi 1
        xml.dDesTipEmi "Normal"
        xml.dCodSeg @c.security_code
        if (info = fiscal_info)
          xml.dInfoFisc info
        end
      end
      xml.gTimb do
        xml.iTiDE document_type_code
        xml.dDesTiDE document_type_description
        xml.dNumTim @document.timbrado.number
        xml.dEst @document.establishment
        xml.dPunExp @document.expedition_point
        xml.dNumDoc @document.number.to_s.rjust(7, "0")
        xml.dFeIniT @document.timbrado.valid_from.iso8601
      end
    end

    def general_data(xml)
      xml.gDatGralOpe do
        xml.dFeEmiDE time(@document.emitted_at)
        xml.gOpeCom do
          transaction_type(xml)
          xml.iTImp 1
          xml.dDesTImp "IVA"
          xml.cMoneOpe CURRENCY
          xml.dDesMoneOpe CURRENCY_DESCRIPTION
        end
        issuer(xml)
        receiver(xml)
      end
    end

    def issuer(xml)
      issuer = @document.issuer
      xml.gEmis do
        xml.dRucEm issuer.ruc
        xml.dDVEmi issuer.ruc_check_digit
        xml.iTipCont issuer.taxpayer_type
        xml.dNomEmi(test? ? TEST_LABEL : issuer.name)
        xml.dNomFanEmi issuer.trade_name if Util.presence(issuer.trade_name)
        xml.dDirEmi issuer.address
        xml.dNumCas issuer.house_number
        xml.cDepEmi issuer.department_code
        xml.dDesDepEmi issuer.department_description
        xml.cDisEmi issuer.district_code if issuer.district_code
        xml.dDesDisEmi issuer.district_description if issuer.district_code
        xml.cCiuEmi issuer.city_code
        xml.dDesCiuEmi issuer.city_description
        xml.dTelEmi issuer.phone.to_s.gsub(/\D/, "")
        xml.dEmailE issuer.email
        xml.dDenSuc issuer.branch_name if Util.presence(issuer.branch_name)
        issuer.economic_activities.each do |activity|
          xml.gActEco do
            xml.cActEco activity.code
            xml.dDesActEco activity.description
          end
        end
      end
    end

    def receiver(xml)
      receiver = @document.receiver
      xml.gDatRec do
        xml.iNatRec receiver.contributor? ? 1 : 2
        xml.iTiOpe receiver.operation_type
        xml.cPaisRec receiver.country
        xml.dDesPaisRe receiver.country_name
        # Con B2F (receptor del exterior) no se informa documento de identidad (D208/D210).
        unless receiver.foreign?
          if receiver.contributor?
            xml.iTiContRec receiver.taxpayer_type
            xml.dRucRec receiver.ruc
            xml.dDVRec receiver.check_digit
          else
            xml.iTipIDRec receiver.document_type
            xml.dDTipIDRec receiver.document_type_description
            xml.dNumIDRec receiver.document_number
          end
        end
        xml.dNomRec receiver.name
        if receiver.foreign?
          xml.dDirRec receiver.address
          xml.dNumCasRec 0
        end
        xml.dEmailRec receiver.email if receiver.email
      end
    end

    def type_data(xml)
      xml.gDtipDE do
        xml.gCamFE do
          xml.iIndPres 1
          xml.dDesIndPres "Operación presencial"
        end
        condition(xml)
        @document.lines.lines.each_with_index { |line, index| item(xml, line, index) }
      end
    end

    def condition(xml)
      xml.gCamCond do
        if @document.condition.is_a?(Cash)
          xml.iCondOpe 1
          xml.dDCondOpe "Contado"
          xml.gPaConEIni do
            xml.iTiPago 1
            xml.dDesTiPag "Efectivo"
            xml.dMonTiPag amount(@totals.general)
            xml.cMoneTiPag CURRENCY
            xml.dDMoneTiPag CURRENCY_DESCRIPTION
          end
        else
          xml.iCondOpe 2
          xml.dDCondOpe "Crédito"
          xml.gPagCred do
            xml.iCondCred 1
            xml.dDCondCred "Plazo"
            xml.dPlazoCre "#{@document.condition.term_days} días"
          end
        end
      end
    end

    def item(xml, line, index)
      xml.gCamItem do
        xml.dCodInt line.code
        xml.dDesProSer(index.zero? && test? ? TEST_LABEL : line.description)
        xml.cUniMed UNIT_CODE
        xml.dDesUniMed UNIT_DESCRIPTION
        xml.dCantProSer amount(line.quantity)
        xml.dInfItem line.info if line.info
        xml.gValorItem do
          xml.dPUniProSer amount(line.unit_price)
          xml.dTotBruOpeItem amount(line.gross)
          xml.gValorRestaItem do
            if line.discount.positive?
              xml.dDescItem amount(line.unit_discount)
              xml.dPorcDesIt amount(line.discount_percentage)
            end
            xml.dTotOpeItem amount(line.net)
          end
        end
        vat(xml, line)
      end
    end

    def vat(xml, line)
      taxed = line.vat_rate.positive?
      xml.gCamIVA do
        xml.iAfecIVA taxed ? 1 : 3
        xml.dDesAfecIVA taxed ? "Gravado IVA" : "Exento"
        xml.dPropIVA taxed ? 100 : 0
        xml.dTasaIVA line.vat_rate
        xml.dBasGravIVA amount(line.vat_base)
        xml.dLiqIVAItem amount(line.vat_amount)
        xml.dBasExe amount(taxed ? 0 : line.net)
      end
    end

    def totals(xml)
      t = @totals
      xml.gTotSub do
        xml.dSubExe amount(t.exempt) if t.exempt.positive?
        xml.dSub5 amount(t.sub5) if t.sub5.positive?
        xml.dSub10 amount(t.sub10) if t.sub10.positive?
        xml.dTotOpe amount(t.operation)
        xml.dTotDesc amount(t.discount)
        xml.dTotDescGlotem 0
        xml.dTotAntItem 0
        xml.dTotAnt 0
        xml.dPorcDescTotal 0
        xml.dDescTotal amount(t.discount)
        xml.dAnticipo 0
        xml.dRedon 0
        xml.dTotGralOpe amount(t.general)
        xml.dIVA5 amount(t.iva5) if t.sub5.positive?
        xml.dIVA10 amount(t.iva10) if t.sub10.positive?
        xml.dTotIVA amount(t.vat)
        xml.dBaseGrav5 amount(t.base5) if t.sub5.positive?
        xml.dBaseGrav10 amount(t.base10) if t.sub10.positive?
        xml.dTBasGraIVA amount(t.base)
      end
    end

    def test? = @c.test
    def amount(value) = Amount.format(value)
    def time(value) = SifenRb.local(value).strftime(TIME_FORMAT)
  end
end

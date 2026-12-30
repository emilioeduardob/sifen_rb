# frozen_string_literal: true

require "date"
require "time"

module SifenRb
  class XmlBuilder
    NS = "http://ekuatia.set.gov.py/sifen/xsd"

    def initialize(document, csc_key:)
      @document = document
      @csc_key = csc_key
    end

    def unsigned_rde_xml
      cdc = @document.build_cdc(csc_key: @csc_key)
      builder = Nokogiri::XML::Builder.new(encoding: "UTF-8") do |xml|
        xml.rDE("xmlns" => NS) do
          xml.dVerFor 150
          xml.DE("Id" => cdc) do
            xml.dDVId cdc[-1].to_i
            xml.dFecFirma timestamp(@document.signed_at)
            xml.dSisFact 1
            xml.gOpeDE do
              xml.iTipEmi @document.tipo_emision
              xml.dDesTipEmi(@document.tipo_emision == 2 ? "Contingencia" : "Normal")
              xml.dCodSeg @document.security_code
            end
            xml.gTimb do
              xml.iTiDE @document.tipo_documento
              xml.dDesTiDE @document.d_des_ti_de
              xml.dNumTim @document.timbrado_number.to_s.rjust(8, "0")
              xml.dEst @document.establishment.to_s.rjust(3, "0")
              xml.dPunExp @document.expedition_point.to_s.rjust(3, "0")
              xml.dNumDoc @document.document_number.to_s.rjust(7, "0")
              xml.dFeIniT format_date(@document.timbrado_start_date)
            end
            xml.gDatGralOpe do
              xml.dFeEmiDE timestamp(@document.issued_at)
              xml.gOpeCom do
                xml.iTipTra @document.tipo_transaccion
                xml.dDesTipTra tip_tra_desc(@document.tipo_transaccion)
                xml.iTImp 1
                xml.dDesTImp "IVA"
                xml.cMoneOpe @document.currency
                xml.dDesMoneOpe currency_desc(@document.currency)
              end
              build_g_emis(xml)
              build_g_dat_rec(xml)
            end
            xml.gDtipDE do
              build_g_dtip_inner(xml)
            end
            build_g_tot_sub(xml, @document.totals)
          end
        end
      end
      builder.to_xml(save_with: Nokogiri::XML::Node::SaveOptions::AS_XML)
    end

    private

    def timestamp(time)
      time.strftime("%Y-%m-%dT%H:%M:%S")
    end

    def format_date(d)
      d = d.to_date if d.respond_to?(:to_date)
      d.strftime("%Y-%m-%d")
    end

    def tip_tra_desc(code)
      {
        1 => "Venta de mercadería",
        2 => "Prestación de servicios",
        3 => "Mixto (Venta de mercadería y servicios)"
      }[code] || "Venta de mercadería"
    end

    def currency_desc(code)
      return "Guaraníes" if code.to_s == "PYG"

      code.to_s
    end

    def build_g_emis(xml)
      e = @document.emisor
      body, dvemi = SifenRb::Document::Sections::Emisor.parse_ruc(e.fetch(:ruc))
      xml.gEmis do
        xml.dRucEm body
        xml.dDVEmi dvemi
        xml.iTipCont Integer(e.fetch(:tipo_contribuyente))
        xml.cTipReg Integer(e.fetch(:tipo_regimen)) if e[:tipo_regimen]
        xml.dNomEmi e.fetch(:razon_social)
        xml.dNomFanEmi(e[:nombre_fantasia]) if e[:nombre_fantasia]
        xml.dDirEmi e.fetch(:address)
        xml.dNumCas(e[:numero_casa] || "0")
        build_location(xml, e, "Emi")
        xml.dTelEmi e.fetch(:phone).to_s.gsub(/\s+/, "")
        xml.dEmailE e.fetch(:email)
        ae = e[:actividad_economica] || { codigo: "47111", descripcion: "Venta al por menor" }
        xml.gActEco do
          xml.cActEco ae.fetch(:codigo)
          xml.dDesActEco ae.fetch(:descripcion)
        end
      end
    end

    def build_g_dat_rec(xml)
      r = @document.receptor
      xml.gDatRec do
        if r[:ruc_or_ci]&.match?(/\A\d+-\d\z/)
          xml.iNatRec 1
          body, dv = SifenRb::Document::Sections::Receptor.parse_ruc(r[:ruc_or_ci])
          dvr = dv.match?(/\A[0-9]\z/) ? dv.to_i : (raise(XmlBuildError, "receptor DV must be digit for B2B"))
          xml.iTiOpe Integer(r.fetch(:tipo_operacion, 1))
          xml.cPaisRec r.fetch(:pais, "PRY")
          xml.dDesPaisRe country_name(r.fetch(:pais, "PRY"))
          xml.iTiContRec Integer(r.fetch(:tipo_contribuyente, 2))
          xml.dRucRec body
          xml.dDVRec dvr
          xml.dNomRec r.fetch(:razon_social)
          build_receptor_contact(xml, r, Integer(r.fetch(:tipo_operacion, 1)))
        else
          operation_type = Integer(r.fetch(:tipo_operacion, 2))
          # B2F (4) buyers carry no identity document.
          identity = if operation_type != 4
                       SifenRb::Document::Sections::Receptor.identity(
                         r, operation_type: operation_type, total: @document.totals.d_tot_gral_ope
                       )
                     end
          xml.iNatRec 2
          xml.iTiOpe operation_type
          xml.cPaisRec r.fetch(:pais, "PRY")
          xml.dDesPaisRe country_name(r.fetch(:pais, "PRY"))
          if identity
            xml.iTipIDRec identity[:type]
            xml.dDTipIDRec identity[:description]
            xml.dNumIDRec identity[:number]
          end
          xml.dNomRec identity ? identity[:name] : r.fetch(:razon_social)
          build_receptor_contact(xml, r, operation_type)
        end
      end
    end

    # With an address the manual also asks for the department and the city (D213 to
    # D224), except for B2F. The address is optional, so without them it is left out.
    def build_receptor_contact(xml, r, operation_type)
      foreign = operation_type == 4
      address = r[:address].to_s.strip
      located = !address.empty? && (foreign || (r[:departamento] && r[:ciudad]))

      if !located && (foreign || @document.tipo_documento == 7)
        raise(XmlBuildError, "receptor address#{', departamento and ciudad' unless foreign} are required")
      end

      xml.dDirRec address if located
      xml.dNumCasRec(r[:numero_casa] || "0")
      build_location(xml, r, "Rec") if located && !foreign
      xml.dEmailRec r[:email] unless r[:email].to_s.empty?
    end

    # Codes and names come from the manual's tables, so there are no defaults.
    def build_location(xml, party, suffix)
      xml.public_send("cDep#{suffix}", code(party, :departamento))
      xml.public_send("dDesDep#{suffix}", value(party, :departamento_descripcion))
      if party[:distrito]
        xml.public_send("cDis#{suffix}", code(party, :distrito))
        xml.public_send("dDesDis#{suffix}", value(party, :distrito_descripcion))
      end
      xml.public_send("cCiu#{suffix}", code(party, :ciudad))
      xml.public_send("dDesCiu#{suffix}", value(party, :ciudad_descripcion))
    end

    def code(party, key)
      Integer(value(party, key).to_s, 10)
    end

    def value(party, key)
      found = party[key]
      raise(XmlBuildError, "#{key} is required") if found.to_s.empty?

      found
    end

    def country_name(code)
      return "Paraguay" if code.to_s == "PRY"

      code.to_s
    end

    def build_g_dtip_inner(xml)
      case @document
      when SifenRb::Document::Factura
        xml.gCamFE do
          xml.iIndPres 2
          xml.dDesIndPres "Operación electrónica"
        end
      when SifenRb::Document::NotaCredito, SifenRb::Document::NotaDebito
        xml.gCamNCDE do
          xml.iMotEmi @document.motivo_codigo
          xml.dDesMotEmi @document.motivo_descripcion
        end
      when SifenRb::Document::NotaRemision
        xml.gCamNRE do
          xml.iMotEmiNR @document.motivo_nr_codigo
          xml.dDesMotEmiNR @document.motivo_nr_descripcion
          xml.iRespEmiNR @document.resp_emision_nr
          xml.dDesRespEmiNR @document.resp_emision_nr_descripcion
        end
      when SifenRb::Document::Autofactura
        build_g_cam_ae(xml)
      end

      build_g_cam_cond(xml)
      @document.item_objects.each_with_index do |it, idx|
        build_g_cam_item(xml, it, idx + 1)
      end
    end

    def build_g_cam_ae(xml)
      v = @document.autofactura_vendedor
      xml.gCamAE do
        xml.iNatVen Integer(v.fetch(:naturaleza))
        xml.dDesNatVen v.fetch(:naturaleza_descripcion)
        xml.iTipIDVen Integer(v.fetch(:tipo_doc))
        xml.dDTipIDVen v.fetch(:tipo_doc_descripcion)
        xml.dNumIDVen v.fetch(:numero_doc)
        xml.dNomVen v.fetch(:nombre)
        xml.dDirVen v.fetch(:direccion)
        xml.dNumCasVen(v[:numero_casa] || "0")
        xml.cDepVen format("%02d", Integer(v.fetch(:departamento, 11)))
        xml.dDesDepVen v.fetch(:departamento_descripcion, "CENTRAL")
        xml.cCiuVen format("%05d", Integer(v.fetch(:ciudad, 1)))
        xml.dDesCiuVen v.fetch(:ciudad_descripcion, "ASUNCION")
        xml.dDirProv v.fetch(:direccion_proveedor)
        xml.cDepProv format("%02d", Integer(v.fetch(:departamento_proveedor, 11)))
        xml.dDesDepProv v.fetch(:departamento_proveedor_desc, "CENTRAL")
        xml.cCiuProv format("%05d", Integer(v.fetch(:ciudad_proveedor, 1)))
        xml.dDesCiuProv v.fetch(:ciudad_proveedor_desc, "ASUNCION")
      end
    end

    def build_g_cam_cond(xml)
      cp = @document.condicion_pago
      if cp == :contado
        code, desc = SifenRb::Document::Sections::CondicionPago.payment_code(@document.payment_method)
        tot = @document.totals
        xml.gCamCond do
          xml.iCondOpe 1
          xml.dDCondOpe "Contado"
          xml.gPaConEIni do
            xml.iTiPago code
            xml.dDesTiPag desc
            xml.dMonTiPag tot.d_tot_gral_ope
            xml.cMoneTiPag @document.currency
            xml.dDMoneTiPag currency_desc(@document.currency)
          end
        end
      else
        xml.gCamCond do
          xml.iCondOpe 2
          xml.dDCondOpe "Crédito"
          xml.gPagCred do
            xml.iCondCred 1
            xml.dDCondCred "Plazo"
            xml.dPlazoCre(@document.due_date&.strftime("%Y-%m-%d") || "30 días")
          end
        end
      end
    end

    def build_g_cam_item(xml, it, n)
      tot = it.line_total
      unit = it.unit_price
      xml.gCamItem do
        xml.dCodInt format("%03d", n)
        xml.dDesProSer it.description
        xml.cUniMed "77"
        xml.dDesUniMed it.unit.to_s
        xml.dCantProSer format_quantity(it.decimal_quantity)
        xml.gValorItem do
          xml.dPUniProSer unit
          xml.dTotBruOpeItem tot
          xml.gValorRestaItem do
            xml.dTotOpeItem tot
          end
        end
        build_g_cam_iva(xml, it)
      end
    end

    def format_quantity(q)
      s = format("%.8f", q).sub(/\.?0+\z/, "")
      s.empty? ? "0" : s
    end

    def build_g_cam_iva(xml, it)
      tot = it.line_total
      base = it.base_imponible
      iva = it.iva_amount
      case it.iva_rate
      when 0
        xml.gCamIVA do
          xml.iAfecIVA 3
          xml.dDesAfecIVA "Exento"
          xml.dPropIVA 0
          xml.dTasaIVA 0
          xml.dBasGravIVA 0
          xml.dLiqIVAItem 0
          xml.dBasExe tot
        end
      when 5
        xml.gCamIVA do
          xml.iAfecIVA 1
          xml.dDesAfecIVA "Gravado IVA"
          xml.dPropIVA 5
          xml.dTasaIVA 5
          xml.dBasGravIVA base
          xml.dLiqIVAItem iva
          xml.dBasExe 0
        end
      when 10
        xml.gCamIVA do
          xml.iAfecIVA 1
          xml.dDesAfecIVA "Gravado IVA"
          xml.dPropIVA 10
          xml.dTasaIVA 10
          xml.dBasGravIVA base
          xml.dLiqIVAItem iva
          xml.dBasExe 0
        end
      end
    end

    def build_g_tot_sub(xml, t)
      xml.gTotSub do
        xml.dSubExe t.d_sub_exe if t.d_sub_exe.positive?
        xml.dSubExo t.d_sub_exo if t.d_sub_exo.positive?
        xml.dSub5 t.d_sub5 if t.d_sub5.positive?
        xml.dSub10 t.d_sub10 if t.d_sub10.positive?
        xml.dTotOpe t.d_tot_ope
        xml.dTotDesc 0
        xml.dTotDescGlotem 0
        xml.dTotAntItem 0
        xml.dTotAnt 0
        xml.dPorcDescTotal 0
        xml.dDescTotal 0
        xml.dAnticipo 0
        xml.dRedon "0.0000"
        xml.dTotGralOpe t.d_tot_gral_ope
        xml.dIVA5 t.d_iva5 if t.d_iva5.positive?
        xml.dIVA10 t.d_iva10 if t.d_iva10.positive?
        xml.dLiqTotIVA5 t.d_iva5 if t.d_iva5.positive?
        xml.dLiqTotIVA10 t.d_iva10 if t.d_iva10.positive?
        xml.dTotIVA t.d_tot_iva if t.d_tot_iva.positive?
        xml.dBaseGrav5 t.d_base_grav5 if t.d_base_grav5.positive?
        xml.dBaseGrav10 t.d_base_grav10 if t.d_base_grav10.positive?
        xml.dTBasGraIVA(t.d_base_grav5 + t.d_base_grav10) if (t.d_base_grav5 + t.d_base_grav10).positive?
        xml.dTotalGs t.d_tot_gral_ope
      end
    end
  end
end

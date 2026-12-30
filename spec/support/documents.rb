# XML mínimo y válido de una factura electrónica al contado (un ítem al 10 %), sin
# <Signature> ni <gCamFuFD>.
module SifenDocuments
  def sample_cdc(number: 1, date: Date.new(2026, 10, 22), security_code: "587326098")
    SifenRb::Cdc.build(document_type: 1, ruc: "80012345", ruc_check_digit: 0, establishment: "001",
                     expedition_point: "001", number: number, taxpayer_type: 2, date: date,
                     security_code: security_code)
  end

  def sample_unsigned_de_xml(cdc: sample_cdc)
    <<~XML.strip
      <?xml version="1.0" encoding="UTF-8"?>
      <rDE xmlns="#{SifenRb::XML_NAMESPACE}" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xsi:schemaLocation="#{SifenRb::XML_NAMESPACE} siRecepDE_v150.xsd">
        <dVerFor>150</dVerFor>
        <DE Id="#{cdc}">
          <dDVId>#{cdc[-1]}</dDVId>
          <dFecFirma>2026-10-22T10:00:00</dFecFirma>
          <dSisFact>1</dSisFact>
          <gOpeDE><iTipEmi>1</iTipEmi><dDesTipEmi>Normal</dDesTipEmi><dCodSeg>#{cdc[34, 9]}</dCodSeg></gOpeDE>
          <gTimb><iTiDE>1</iTiDE><dDesTiDE>Factura electrónica</dDesTiDE><dNumTim>80012345</dNumTim><dEst>001</dEst><dPunExp>001</dPunExp><dNumDoc>#{cdc[17, 7]}</dNumDoc><dFeIniT>2026-10-01</dFeIniT></gTimb>
          <gDatGralOpe>
            <dFeEmiDE>2026-10-22T10:00:00</dFeEmiDE>
            <gOpeCom><iTipTra>1</iTipTra><dDesTipTra>Venta de mercadería</dDesTipTra><iTImp>1</iTImp><dDesTImp>IVA</dDesTImp><cMoneOpe>PYG</cMoneOpe><dDesMoneOpe>Guarani</dDesMoneOpe></gOpeCom>
            <gEmis>
              <dRucEm>80012345</dRucEm><dDVEmi>0</dDVEmi><iTipCont>2</iTipCont><dNomEmi>EMPRESA DE PRUEBA S.A.</dNomEmi>
              <dDirEmi>Avda. España</dDirEmi><dNumCas>123</dNumCas><cDepEmi>1</cDepEmi><dDesDepEmi>CAPITAL</dDesDepEmi>
              <cCiuEmi>1</cCiuEmi><dDesCiuEmi>ASUNCION (DISTRITO)</dDesCiuEmi><dTelEmi>021123456</dTelEmi><dEmailE>facturas@example.com</dEmailE>
              <gActEco><cActEco>47721</cActEco><dDesActEco>Venta al por menor de productos farmacéuticos</dDesActEco></gActEco>
            </gEmis>
            <gDatRec><iNatRec>1</iNatRec><iTiOpe>2</iTiOpe><cPaisRec>PRY</cPaisRec><dDesPaisRe>Paraguay</dDesPaisRe><iTiContRec>2</iTiContRec><dRucRec>88899990</dRucRec><dDVRec>0</dDVRec><dNomRec>CLIENTE DE PRUEBA</dNomRec></gDatRec>
          </gDatGralOpe>
          <gDtipDE>
            <gCamFE><iIndPres>1</iIndPres><dDesIndPres>Operación presencial</dDesIndPres></gCamFE>
            <gCamCond><iCondOpe>1</iCondOpe><dDCondOpe>Contado</dDCondOpe><gPaConEIni><iTiPago>1</iTiPago><dDesTiPag>Efectivo</dDesTiPag><dMonTiPag>110000</dMonTiPag><cMoneTiPag>PYG</cMoneTiPag><dDMoneTiPag>Guarani</dDMoneTiPag></gPaConEIni></gCamCond>
            <gCamItem>
              <dCodInt>ABC123</dCodInt><dDesProSer>PRODUCTO DE PRUEBA</dDesProSer><cUniMed>77</cUniMed><dDesUniMed>UNI</dDesUniMed><dCantProSer>1</dCantProSer>
              <gValorItem><dPUniProSer>110000</dPUniProSer><dTotBruOpeItem>110000</dTotBruOpeItem><gValorRestaItem><dTotOpeItem>110000</dTotOpeItem></gValorRestaItem></gValorItem>
              <gCamIVA><iAfecIVA>1</iAfecIVA><dDesAfecIVA>Gravado IVA</dDesAfecIVA><dPropIVA>100</dPropIVA><dTasaIVA>10</dTasaIVA><dBasGravIVA>100000</dBasGravIVA><dLiqIVAItem>10000</dLiqIVAItem><dBasExe>0</dBasExe></gCamIVA>
            </gCamItem>
          </gDtipDE>
          <gTotSub>
            <dSub10>110000</dSub10><dTotOpe>110000</dTotOpe><dTotDesc>0</dTotDesc><dTotDescGlotem>0</dTotDescGlotem><dTotAntItem>0</dTotAntItem><dTotAnt>0</dTotAnt>
            <dPorcDescTotal>0</dPorcDescTotal><dDescTotal>0</dDescTotal><dAnticipo>0</dAnticipo><dRedon>0</dRedon><dTotGralOpe>110000</dTotGralOpe>
            <dIVA10>10000</dIVA10><dTotIVA>10000</dTotIVA><dBaseGrav10>100000</dBaseGrav10><dTBasGraIVA>100000</dTBasGraIVA>
          </gTotSub>
        </DE>
      </rDE>
    XML
  end

  # Agrega <gCamFuFD> (después de la firma) para tener un documento completo.
  def with_qr_group(signed_xml, qr_url:)
    signed_xml.sub("</rDE>", "<gCamFuFD><dCarQR>#{CGI.escapeHTML(qr_url)}</dCarQR></gCamFuFD></rDE>")
  end
end

RSpec.configure { |config| config.include SifenDocuments }

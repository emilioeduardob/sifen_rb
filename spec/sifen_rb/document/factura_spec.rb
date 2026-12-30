# frozen_string_literal: true

require "spec_helper"
require "date"

RSpec.describe SifenRb::Document::Factura do
  let(:emisor) do
    {
      ruc: "8012345-6",
      razon_social: "Mi Empresa SA",
      nombre_fantasia: "MiEmpresa",
      address: "Av. Mariscal López 1234",
      phone: "+59521123456",
      email: "factura@miempresa.com",
      departamento: 1,
      departamento_descripcion: "CAPITAL",
      ciudad: 1,
      ciudad_descripcion: "ASUNCION (DISTRITO)",
      tipo_contribuyente: 2,
      tipo_regimen: 8
    }
  end

  let(:receptor) do
    {
      tipo_operacion: 1,
      ruc_or_ci: "1234567-8",
      razon_social: "Cliente SA",
      address: "Av. España 456",
      email: "cliente@example.com",
      pais: "PRY"
    }
  end

  let(:factura) do
    described_class.new(
      timbrado_number: "12345678",
      timbrado_start_date: Date.new(2024, 1, 1),
      establishment: "001",
      expedition_point: "001",
      document_number: "0000047",
      issue_date: Date.new(2024, 1, 15),
      currency: "PYG",
      emisor: emisor,
      receptor: receptor,
      items: [
        {
          description: "Item A",
          quantity: 2,
          unit: "UNI",
          unit_price: 50_000,
          iva_rate: 10,
          tax_type: :included
        }
      ],
      condicion_pago: :contado,
      payment_method: :efectivo,
      security_code: "123456789"
    )
  end

  before do
    SifenRb.configure do |c|
      c.csc_key = "ABCDEFGH12345678"
    end
  end

  describe "#to_xml" do
    it "produces parseable XML" do
      xml = factura.to_xml
      expect { Nokogiri::XML(xml) { |c| c.noblanks } }.not_to raise_error
    end

    it "includes tipo de documento 1 in gTimb" do
      xml = factura.to_xml
      doc = Nokogiri::XML(xml)
      expect(doc.at_xpath("//*[local-name()='iTiDE']")&.text&.to_i).to eq(1)
    end

    it "sets DE Id to CDC" do
      xml = factura.to_xml
      doc = Nokogiri::XML(xml)
      de = doc.at_xpath("//*[local-name()='DE']")
      cdc = factura.build_cdc(csc_key: SifenRb.configuration.csc_key)
      expect(de["Id"]).to eq(cdc)
      expect(doc.at_xpath("//*[local-name()='dCodSeg']").text).to eq(cdc[34, 9])
    end
  end

  describe "issuer location" do
    it "informs it with the district when given" do
      emisor.merge!(distrito: 1, distrito_descripcion: "ASUNCION (DISTRITO)")
      node = Nokogiri::XML(factura.to_xml).at_xpath("//*[local-name()='gEmis']")

      expect(node.element_children.map(&:name).grep(/Dep|Dis|Ciu/)).to eq(
        %w[cDepEmi dDesDepEmi cDisEmi dDesDisEmi cCiuEmi dDesCiuEmi]
      )
    end

    it "is required: there is no default city" do
      emisor.delete(:ciudad)

      expect { factura.to_xml }.to raise_error(SifenRb::XmlBuildError, /ciudad/)
    end
  end

  describe "dates" do
    it "keeps the emission date of the CDC and signs with the current time" do
      doc = Nokogiri::XML(factura.to_xml)
      text = ->(tag) { doc.at_xpath("//*[local-name()='#{tag}']").text }

      expect(text.call("dFeEmiDE")).to start_with("2024-01-15T")
      expect(factura.build_cdc[25, 8]).to eq("20240115")
      expect(text.call("dFecFirma")).to start_with(Date.today.strftime("%Y-%m-%d"))
    end
  end

  describe "buyer without RUC" do
    def receptor_of(buyer, price: 1000)
      doc = described_class.new(
        timbrado_number: "12345678", timbrado_start_date: Date.new(2024, 1, 1),
        establishment: "001", expedition_point: "001", document_number: "0000049",
        issue_date: Date.new(2024, 1, 15), emisor: emisor,
        receptor: { razon_social: "Juan Perez" }.merge(buyer),
        items: [{ description: "P", quantity: 1, unit: "UNI", unit_price: price, iva_rate: 10, tax_type: :included }]
      )
      node = Nokogiri::XML(doc.to_xml).at_xpath("//*[local-name()='gDatRec']")
      node.element_children.to_h { |child| [child.name, child.text] }
    end

    let(:location) do
      { address: "Palma 100", departamento: 1, departamento_descripcion: "CAPITAL",
        ciudad: "1", ciudad_descripcion: "ASUNCION (DISTRITO)" }
    end

    it "informs the address with its department and city, for any buyer" do
      [{ ruc_or_ci: "1234567" }, { ruc_or_ci: "1234567-8", tipo_operacion: 1 }].each do |buyer|
        fields = receptor_of(buyer.merge(location))

        expect(fields.keys).to include("dDirRec", "dNumCasRec", "cDepRec", "dDesDepRec", "cCiuRec", "dDesCiuRec")
        expect(fields.keys.index("dNumCasRec")).to be < fields.keys.index("cDepRec")
      end
    end

    it "leaves the address out without department and city, and empty fields too" do
      [{ address: "Palma 100" }, location.merge(address: "")].each do |contact|
        fields = receptor_of({ ruc_or_ci: "1234567-8", email: "" }.merge(contact))

        expect(fields.keys).not_to include("dDirRec", "cDepRec", "cCiuRec", "dEmailRec")
      end
    end

    it "informs the cédula" do
      expect(receptor_of({ ruc_or_ci: "1.234.567" })).to include(
        "iNatRec" => "2", "iTipIDRec" => "1", "dDTipIDRec" => "Cédula paraguaya",
        "dNumIDRec" => "1234567", "dNomRec" => "Juan Perez"
      )
    end

    it "takes a buyer without document as innominate" do
      expect(receptor_of({ ruc_or_ci: "" })).to include(
        "iTipIDRec" => "5", "dNumIDRec" => "0", "dNomRec" => "Sin Nombre"
      )
    end

    it "uses the document type given" do
      expect(receptor_of({ ruc_or_ci: "AB123", tipo_documento: 2 })).to include(
        "iTipIDRec" => "2", "dNumIDRec" => "AB123"
      )
    end

    it "asks for a document when it is required or its type is unknown" do
      expect { receptor_of({ ruc_or_ci: "" }, price: 60_000_000) }.to raise_error(SifenRb::XmlBuildError)
      expect { receptor_of({ ruc_or_ci: "", tipo_operacion: 1 }) }.to raise_error(SifenRb::XmlBuildError)
      expect { receptor_of({ ruc_or_ci: "AB123" }) }.to raise_error(SifenRb::XmlBuildError)
    end
  end

  describe "IVA included" do
    it "computes 10% included IVA as price * 10 / 110" do
      item = factura.item_objects.first
      expect(item.iva_amount).to eq((50_000 * 2 * 10) / 110)
    end

    it "computes 5% included IVA as price * 5 / 105" do
      f = described_class.new(
        timbrado_number: "12345678",
        timbrado_start_date: Date.new(2024, 1, 1),
        establishment: "001",
        expedition_point: "001",
        document_number: "0000048",
        issue_date: Date.new(2024, 1, 15),
        emisor: emisor,
        receptor: receptor,
        items: [
          {
            description: "B",
            quantity: 1,
            unit: "UNI",
            unit_price: 105_000,
            iva_rate: 5,
            tax_type: :included
          }
        ],
        condicion_pago: :contado,
        payment_method: :efectivo,
        security_code: "987654321"
      )
      item = f.item_objects.first
      expect(item.iva_amount).to eq((105_000 * 5) / 105)
    end
  end

  describe "mixed items totals" do
    it "sums exenta, 5% and 10% bases and IVA in gTotSub" do
      f = described_class.new(
        timbrado_number: "12345678",
        timbrado_start_date: Date.new(2024, 1, 1),
        establishment: "001",
        expedition_point: "001",
        document_number: "0000050",
        issue_date: Date.new(2024, 1, 15),
        emisor: emisor,
        receptor: receptor,
        items: [
          { description: "Ex", quantity: 1, unit: "UNI", unit_price: 10_000, iva_rate: 0, tax_type: :included },
          { description: "V5", quantity: 1, unit: "UNI", unit_price: 105_000, iva_rate: 5, tax_type: :included },
          { description: "V10", quantity: 1, unit: "UNI", unit_price: 110_000, iva_rate: 10, tax_type: :included }
        ],
        condicion_pago: :contado,
        payment_method: :efectivo,
        security_code: "456789012"
      )
      t = f.totals
      expect(t.d_sub_exe).to eq(10_000)
      expect(t.d_sub5).to eq(100_000)
      expect(t.d_iva5).to eq(5_000)
      expect(t.d_sub10).to eq(100_000)
      expect(t.d_iva10).to eq(10_000)
      expect(t.d_tot_ope).to eq(10_000 + 105_000 + 110_000)
    end
  end
end

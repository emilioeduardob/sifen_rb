# frozen_string_literal: true

module SifenRb
  # Objetos de datos con los que la aplicación describe lo que quiere emitir. La gema no conoce
  # modelos ni base de datos: la app traduce los suyos a estos objetos.

  # Actividad económica declarada en el RUC.
  Activity = Data.define(:code, :description)

  # Emisor (grupo D2): los datos deben coincidir con lo declarado en el RUC.
  # taxpayer_type: 1 = persona física, 2 = persona jurídica. Los códigos geográficos son los de
  # las tablas de SIFEN.
  Issuer = Data.define(:ruc, :ruc_check_digit, :taxpayer_type, :name, :trade_name, :address, :house_number,
                       :department_code, :department_description, :district_code, :district_description,
                       :city_code, :city_description, :phone, :email, :branch_name, :economic_activities) do
    def initialize(trade_name: nil, house_number: "0", district_code: nil, district_description: nil, branch_name: nil,
                   **attributes)
      super
    end
  end

  # Timbrado electrónico (grupo C). En SIFEN el de pruebas es distinto del de producción.
  Timbrado = Data.define(:number, :valid_from, :valid_to) do
    def initialize(valid_to: nil, **attributes) = super
  end

  # Ítem de venta. +discount+ es el descuento total de la línea, en guaraníes; +vat_rate+, 0, 5 o 10.
  # Los precios incluyen IVA.
  Item = Data.define(:code, :description, :quantity, :unit_price, :vat_rate, :discount, :info) do
    def initialize(discount: 0, info: nil, **attributes) = super
  end

  # Descuento global sobre los ítems de una tasa de IVA: se reparte proporcionalmente entre ellos.
  Discount = Data.define(:vat_rate, :amount)

  # Condición de la operación de una factura (grupo E7).
  Cash = Data.define
  Credit = Data.define(:term_days)

  # Documento que acredita una nota de crédito: electrónico (por su CDC) o impreso (anterior a SIFEN).
  ElectronicReference = Data.define(:cdc)
  PrintedReference = Data.define(:timbrado_number, :establishment, :expedition_point, :number, :date)

  # +reason_description+ sale del catálogo (REASONS) según +reason_code+ si no se indica.
  CreditNoteData = Data.define(:reason_code, :reason_description, :reference) do
    def initialize(reason_code:, reference:, reason_description: self.class::REASONS.fetch(reason_code))
      super(reason_code: reason_code, reason_description: reason_description, reference: reference)
    end
  end

  # iMotEmi → dDesMotEmi (DE_Types_v150.xsd, tdDesMotEmi). El XSD no empareja códigos y textos:
  # se asumió el orden de la enumeración; confirmar contra el manual técnico v150.
  CreditNoteData::REASONS = {
    1 => "Devolución y Ajuste de precios", 2 => "Devolución", 3 => "Descuento", 4 => "Bonificación",
    5 => "Crédito incobrable", 6 => "Recupero de costo", 7 => "Recupero de gasto", 8 => "Ajuste de precio"
  }.freeze

  # Rango de números a inutilizar. +document_type+ es el iTiDE; +event_id+ no debe repetirse.
  Invalidation = Data.define(:event_id, :timbrado_number, :number_from, :number_to, :document_type, :reason, :series) do
    def initialize(series: nil, **attributes) = super
  end

  # Comprobante a emitir. Es una factura (iTiDE 1) salvo que tenga +credit_note+ (iTiDE 5).
  #
  # +establishment+ y +expedition_point+ van con 3 dígitos ("001"); +emitted_at+ es la fecha de
  # emisión (ver SifenRb.emission_time); +condition+ es Cash o Credit (solo facturas);
  # +export_info+ es el texto de dInfoFisc de una exportación (ver Export::Data.info_text).
  Document = Data.define(:issuer, :receiver, :lines, :timbrado, :establishment, :expedition_point, :number,
                         :emitted_at, :condition, :export_info, :credit_note) do
    def initialize(condition: Cash.new, export_info: nil, credit_note: nil, **attributes) = super

    def type = credit_note ? 5 : 1
  end

  # Credenciales y ambiente ("test" o "production") de un emisor. Cualquier objeto con
  # `environment`, `csc_id`, `csc`, `credentials` y `endpoint(servicio)` sirve igual.
  Setting = Data.define(:environment, :csc_id, :csc, :credentials, :endpoint_overrides) do
    def initialize(csc_id: nil, csc: nil, endpoint_overrides: {}, **attributes) = super

    def test? = environment.to_s == "test"

    def endpoint(service) = Util.presence(endpoint_overrides[service]) || Endpoints.url(environment, service)
  end
end

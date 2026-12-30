# sifen_rb

Facturación electrónica de Paraguay (SIFEN, DNIT), Manual Técnico v150, en Ruby sin Rails:
CDC, XML del documento, firma XMLDSig, QR, validación contra los XSD oficiales, web services
SOAP con TLS mutuo, eventos, lotes, KuDE y un SIFEN simulado.

Documentos soportados: **factura electrónica (1)** y **nota de crédito electrónica (5)**, en
guaraníes, incluida la factura de exportación. Nota de débito, remisión y autofactura no están.

## Instalación

```ruby
gem "sifen_rb", github: "emilioeduardob/sifen_rb", ref: "<commit>"
```

Requiere Ruby 3.2 o superior.

## Uso

```ruby
require "sifen_rb"

setting = SifenRb::Setting.new(
  environment: "test", # o "production"
  csc_id: "0001", csc: ENV.fetch("SIFEN_CSC"),
  credentials: SifenRb::Credentials.new(p12: File.binread("certificado.p12"), password: ENV.fetch("SIFEN_P12_PASSWORD"))
)

items = [ SifenRb::Item.new(code: "7001", description: "Producto", quantity: 1, unit_price: 110_000, vat_rate: 10) ]
total = 110_000

document = SifenRb::Document.new(
  issuer: SifenRb::Issuer.new(
    ruc: "80012345", ruc_check_digit: "0", taxpayer_type: 2, name: "EMPRESA S.A.", address: "Avda. España",
    department_code: 1, department_description: "CAPITAL", city_code: 1, city_description: "ASUNCION (DISTRITO)",
    phone: "021123456", email: "facturas@example.com",
    economic_activities: [ SifenRb::Activity.new(code: "47721", description: "Venta al por menor") ]
  ),
  receiver: SifenRb::Receiver.build(name: "Ana Gómez", document: "1234567", total: total),
  lines: SifenRb::Lines.new(items, total: total),
  timbrado: SifenRb::Timbrado.new(number: "12345678", valid_from: Date.new(2026, 1, 1)),
  establishment: "001", expedition_point: "001", number: 1,
  emitted_at: SifenRb.emission_time(date: Date.today, created_at: Time.now),
  condition: SifenRb::Cash.new # o SifenRb::Credit.new(term_days: 30)
)

issued = SifenRb::Emitter.new(setting).issue(document) # lanza SifenRb::Error con el motivo en español
result = SifenRb::Client.new(setting).receive(issued.xml_signed)
result.outcome # :approved, :approved_with_observations, :rejected o :retryable
```

Nota de crédito: el mismo `Document` con `credit_note: SifenRb::CreditNoteData.new(reason_code:,
reference:)`, donde `reference` es un `ElectronicReference` (CDC) o un `PrintedReference`. Los
motivos están en `CreditNoteData::REASONS`.

## Qué tiene que hacer la aplicación

La gema no guarda nada ni corre procesos. Cada proyecto necesita:

- **Guardar** por documento: CDC, código de seguridad, XML firmado, QR, estado, intentos,
  `signed_at`, `next_attempt_at`, protocolo y respuesta. Guardá el XML firmado tal cual.
- **Cifrar** el `.p12`, su contraseña y el CSC.
- **Cola:** tomar los firmados pendientes, reclamarlos con un bloqueo (dos procesos nunca deben
  enviar el mismo) y reservarlos por `RetryPolicy::LEASE`.
- **Enviar:** desde el segundo intento, `Transmission.lookup` antes de `Client#receive`.
  `Transmission.apply` devuelve los cambios a guardar (estado, próxima vez, motivo).
- **Plazos:** `RetryPolicy` (72 h desde la firma, 120 h desde la emisión) para avisar antes de vencer.
- **Lotes** (opcional): `Client#receive_batch` / `query_batch`, `Transmission.batch` y
  `Transmission.release`.
- **Cancelación e inutilización:** `Emitter#cancellation` / `#invalidation` (con un
  `SifenRb::Invalidation`), `Client#send_event` y `Transmission.apply_event`.
  Plazo de cancelación: 48 h para facturas y 168 h para el resto.
- **KuDE:** la gema arma el ticket de 80 mm: `Kude::Ticket.new(Kude::Ticket::Data.new(...))`, para
  imprimir con `Kude::EscPos` o como texto. El PDF no está en la gema porque su diseño depende de
  cada emisor (logo, formato, datos propios): lo genera la aplicación, con sus datos o a partir de
  `Ticket#entries`.

- **Exportación:** `Export::Checks.client` y `.data` dicen qué falta antes de emitir.

`IssuerChecks.missing` dice qué datos del emisor faltan y `Certificate#problems` qué rechazaría
SIFEN del certificado.

## Desarrollo sin certificado

`SifenRb::SimulatedTransport` es un SIFEN local que valida XSD y firma, y permite programar fallos:

```ruby
transport = SifenRb::SimulatedTransport.new.script(:timeout, [ :reject, "1311", "RUC inválido" ])
client = SifenRb::Client.new(setting, transport: transport)
```

Nunca lo uses en producción, y no reemplaza la prueba contra el ambiente de pruebas de la DNIT.

## Estado de verificación

Probado contra SIFEN de pruebas (desde la aplicación de la que se extrajo, diciembre de 2026):
factura, nota de crédito y cancelación.

**Sin verificar contra SIFEN real:** lotes (contenido del zip, límite de 50, códigos de
respuesta), inutilización, códigos de la consulta de RUC, exportación (IVA y tipo de operación, a
confirmar con un contador) y el emparejamiento código/texto de los motivos de la nota de crédito.

Conocido: un cliente con documento que no es RUC ni cédula (por ejemplo alfanumérico) se informa
con `dDTipIDRec` «Otro», que el XSD rechaza.

## Pruebas

```bash
bundle exec rspec
```

Los certificados de los specs son autofirmados y se generan en memoria. Nunca subas un
certificado, un CSC ni datos reales a este repositorio.

## Licencia

MIT

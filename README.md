# sifen_rb

Framework-agnostic Ruby library for **Paraguay SET / SIFEN** electronic invoicing: CDC generation, DE XML (XSD v150-oriented structure), XML exclusive-C14N + RSA-SHA256 signing, QR payload, and HTTP client helpers for the official endpoints.

## Requirements

- Ruby >= 3.1
- Runtime gem: `nokogiri` >= 1.15

## Installation

Add to your `Gemfile`:

```ruby
gem "sifen_rb", path: "../sifen_rb" # or from rubygems when published
```

## Configuration

### Single-tenant (global)

```ruby
require "sifen_rb"

SifenRb.configure do |c|
  c.environment        = :test            # :test or :production
  c.ruc                = "80123456-7"
  c.csc                = "0001"
  c.csc_key            = "YOUR_CSC_KEY_FROM_SET"
  c.certificate_path   = "/path/to/cert.pem"
  c.private_key_path   = "/path/to/key.pem"
  c.timeout            = 30
  c.logger             = Logger.new($stdout) # optional
end

client = SifenRb::Client.new
```

### Multi-tenant (per organization)

Use a fresh `SifenRb::Configuration` per tenant and pass it to `Client` (and `Signer` when signing manually):

```ruby
config = SifenRb::Configuration.new(
  environment: :production,
  ruc: org.ruc,
  csc_key: org.csc_key,
  certificate_pem: org.cert_pem,
  private_key_pem: org.key_pem,
  timeout: 30
)

client = SifenRb::Client.new(config)
response = client.submit(factura)
```

## Endpoints

| Environment | Base URL |
|-------------|----------|
| Test | `https://sifen-test.set.gov.py/de/ws` |
| Production | `https://sifen.set.gov.py/de/ws` |

Typical paths: `/sync/recibe`, `/sync/recibe-lote`, `/consulta`, `/evento`, `/consulta-ruc` (wired in `SifenRb::Client`).

## Document example (Factura)

```ruby
factura = SifenRb::Document::Factura.new(
  timbrado_number: "12345678",
  timbrado_start_date: Date.new(2024, 1, 1),
  establishment: "001",
  expedition_point: "001",
  document_number: "0000047",
  issue_date: Date.today,
  currency: "PYG",
  emisor: {
    ruc: "8012345-6",
    razon_social: "Mi Empresa SA",
    address: "Av. …",
    phone: "+59521…",
    email: "factura@example.com",
    tipo_contribuyente: 2,
    tipo_regimen: 8,
    departamento: 1, departamento_descripcion: "CAPITAL",   # codes of SET's tables
    ciudad: 1, ciudad_descripcion: "ASUNCION (DISTRITO)"     # distrito is optional
  },
  receptor: {
    tipo_operacion: 1,
    ruc_or_ci: "1234567-8",
    razon_social: "Cliente SA",
    address: "…",
    email: "cliente@example.com",
    pais: "PRY"
  },
  items: [
    {
      description: "Producto",
      quantity: 2,
      unit: "UNI",
      unit_price: 50_000,
      iva_rate: 10,
      tax_type: :included
    }
  ],
  condicion_pago: :contado,
  payment_method: :efectivo
)

xml = factura.to_xml(csc_key: config.csc_key)
signed = SifenRb::Signer.new(config).sign(xml, cdc: factura.build_cdc(csc_key: config.csc_key))
response = SifenRb::Client.new(config).submit(factura)

# The QR URL is added to the signed XML (dCarQR); it needs config.csc and config.csc_key.
```

## Test helper (optional)

```ruby
require "sifen_rb"
require "sifen_rb/test_helper"

SifenRb::TestHelper.stub_submit!
# … exercise your service …
SifenRb::TestHelper.reset!
```

## License

MIT

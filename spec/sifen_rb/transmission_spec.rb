require "spec_helper"

RSpec.describe SifenRb::Transmission do
  let(:now) { Time.utc(2026, 10, 22, 12) }
  let(:timing) { { attempts: 1, signed_at: now, emitted_at: now, now: now } }

  def result(outcome, **attrs) = SifenRb::Client::Result.new(outcome: outcome, **attrs)

  it "guarda la aprobación y el rechazo como definitivos" do
    expect(described_class.apply(result(:approved, protocol: "1"), **timing))
      .to include(state: "approved", protocol: "1", approved_at: now, next_attempt_at: nil, last_error: nil)
    expect(described_class.apply(result(:rejected, code: "1311"), **timing)).to include(state: "rejected", last_error: "1311")
  end

  it "reprograma con espera creciente y falla al agotar el plazo" do
    retried = described_class.apply(result(:retryable, message: "ocupado"), **timing.merge(attempts: 3))
    expect(retried).to eq(last_error: "ocupado", next_attempt_at: now + 15 * 60)

    late = described_class.apply(result(:retryable, message: "ocupado"), **timing.merge(signed_at: now - 72 * 3600))
    expect(late).to include(state: "failed", next_attempt_at: nil)
    expect(late[:last_error]).to include("72 h")
  end

  it "decide qué hacer con cada documento de un lote" do
    item = result(:approved, cdc: "a")
    processed = SifenRb::Client::BatchResult.new(outcome: :processed, items: [ item ])
    processing = SifenRb::Client::BatchResult.new(outcome: :processing)

    expect(described_class.batch(processed, %w[a b], batch_number: "9"))
      .to eq("a" => [ :apply, item ], "b" => [ :release, "El lote 9 no informó este documento" ])
    expect(described_class.batch(processing, %w[a], batch_number: "9")["a"].first).to eq(:wait)
  end

  it "traduce la respuesta de un evento" do
    now = Time.now
    approved = SifenRb::Client::Result.new(outcome: :approved, protocol: "1")
    unknown = SifenRb::Client::Result.new(outcome: :retryable, message: "timeout")

    expect(described_class.apply_event(approved, now: now)).to eq(state: "approved", protocol: "1", approved_at: now, last_error: nil)
    expect(described_class.apply_event(unknown, now: now)).to eq(last_error: "timeout")
  end

  it "devuelve a la cola un documento de un lote, salvo que ya no haya plazo" do
    now = Time.now
    timing = { attempts: 1, emitted_at: nil, now: now }

    expect(described_class.release("sin lote", signed_at: now, **timing)).to include(state: "signed", last_error: "sin lote")
    expect(described_class.release("sin lote", signed_at: now - 80 * 3600, **timing)).to include(state: "failed")
  end
end

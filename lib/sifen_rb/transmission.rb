# frozen_string_literal: true

module SifenRb
  # Qué hacer con lo que responde SIFEN. La aplicación guarda el estado de cada documento; estas
  # funciones devuelven los cambios a aplicar, con estas claves:
  #
  #   state ("signed", "sent", "approved", "approved_with_observations", "rejected", "failed"),
  #   protocol, approved_at, next_attempt_at, last_error
  #
  # Las claves ausentes no cambian.
  module Transmission
    # Espera entre consultas del resultado de un lote.
    POLL_DELAY = 5 * 60

    module_function

    # Desde el segundo intento conviene consultar el CDC antes de reenviar: si el envío anterior sí
    # llegó (por ejemplo, se cortó la respuesta), el resultado es el registrado. nil = hay que enviar.
    def lookup(client, cdc)
      found = client.query(cdc)
      case found.outcome
      when :found then Client::Result.new(outcome: :approved, code: found.code, message: "Ya estaba registrado en SIFEN", protocol: found.protocol)
      when :not_found then nil
      else found
      end
    end

    # Resultado de un envío (Client::Result): aprobado, aprobado con observaciones o rechazado
    # (definitivo); si no se pudo saber, reprograma con espera creciente hasta agotar el plazo.
    def apply(result, attempts:, signed_at:, emitted_at:, now:)
      case result.outcome
      when :approved, :approved_with_observations
        { state: result.outcome.to_s, protocol: result.protocol, approved_at: now, next_attempt_at: nil,
          last_error: (result.message if result.outcome == :approved_with_observations) }
      when :rejected
        { state: "rejected", next_attempt_at: nil, last_error: result.message || result.code }
      else
        retry_later(result.message, attempts: attempts, signed_at: signed_at, emitted_at: emitted_at, now: now)
      end
    end

    # Resultado de un evento (cancelación o inutilización). Sin una respuesta definitiva no cambia
    # el estado: se puede reenviar.
    def apply_event(result, now:)
      case result.outcome
      when :approved then { state: "approved", protocol: result.protocol, approved_at: now, last_error: nil }
      when :rejected then { state: "rejected", last_error: result.message || result.code }
      else { last_error: result.message }
      end
    end

    # Documento de un lote que hay que volver a enviar: queda "signed" (o "failed" si ya no hay plazo).
    def release(message, **timing)
      { state: "signed" }.merge(retry_later(message, **timing))
    end

    def retry_later(message, attempts:, signed_at:, emitted_at:, now:, delay: RetryPolicy.delay(attempts))
      next_attempt_at = now + delay
      unless RetryPolicy.expired?(next_attempt_at, signed_at: signed_at, emitted_at: emitted_at)
        return { last_error: message, next_attempt_at: next_attempt_at }
      end

      { state: "failed", next_attempt_at: nil,
        last_error: "No se pudo transmitir a tiempo (#{message}). #{RetryPolicy.expiry_message(next_attempt_at, emitted_at: emitted_at)}" }
    end

    # Qué hacer con cada documento de un lote consultado (Client::BatchResult). Devuelve
    # {cdc => [acción, dato]}, donde la acción es:
    #   :apply   dato = Client::Result del DE (usar Transmission.apply)
    #   :wait    el lote sigue pendiente; dato = motivo (reprogramar la consulta con delay: POLL_DELAY)
    #   :release volver a enviar (consultando antes el CDC); dato = motivo
    def batch(result, cdcs, batch_number:)
      items = result.outcome == :processed ? result.items.to_h { |item| [ item.cdc, item ] } : {}
      cdcs.to_h do |cdc|
        [ cdc, batch_action(result, items[cdc], batch_number) ]
      end
    end

    def batch_action(result, item, batch_number)
      case result.outcome
      when :processed
        if item.nil?
          [ :release, "El lote #{batch_number} no informó este documento" ]
        elsif item.outcome == :retryable
          [ :release, item.message || "SIFEN no pudo procesar el documento (#{item.code})" ]
        else
          [ :apply, item ]
        end
      when :processing then [ :wait, "El lote #{batch_number} sigue en procesamiento en SIFEN" ]
      when :unknown then [ :release, "SIFEN no conoce el lote #{batch_number}" ]
      else [ :wait, result.message || "No se pudo consultar el lote #{batch_number}" ]
      end
    end
    private_class_method :batch_action
  end
end

# frozen_string_literal: true

module SifenRb
  # Reintentos de la transmisión: espera creciente entre intentos y dos plazos máximos (manual técnico
  # v150 §6, "transmisión normal"): 72 h desde la firma y 120 h desde la emisión. Rige el que venza antes.
  #
  # Los tiempos son segundos; +signed_at+ y +emitted_at+ pueden ser nil.
  module RetryPolicy
    WINDOW = 72 * 3600
    EMISSION_WINDOW = 120 * 3600
    # Desde cuánto antes del vencimiento se avisa de un documento todavía sin transmitir.
    WARNING = 12 * 3600
    DELAYS = [ 1, 5, 15, 30, 60, 120, 240 ].map { |minutes| minutes * 60 }.freeze
    # Mientras un intento está en curso el documento queda "reservado" por este tiempo; si el
    # proceso muere, vuelve a estar pendiente cuando vence.
    LEASE = 5 * 60

    module_function

    # Espera después del intento número +attempts+ (1 = el primero).
    def delay(attempts) = DELAYS[(attempts.to_i - 1).clamp(0, DELAYS.size - 1)]

    # Último momento para transmitir; nil si no se conoce ninguna de las dos fechas.
    def deadline(signed_at:, emitted_at:) = [ signed_at && signed_at + WINDOW, emitted_at && emitted_at + EMISSION_WINDOW ].compact.min

    def expired?(now, signed_at:, emitted_at:)
      limit = deadline(signed_at: signed_at, emitted_at: emitted_at)
      !limit.nil? && now > limit
    end

    # Por vencer: sin vencer todavía, pero dentro del margen de aviso.
    def expiring?(now, signed_at:, emitted_at:)
      limit = deadline(signed_at: signed_at, emitted_at: emitted_at)
      !limit.nil? && now <= limit && limit - now <= WARNING
    end

    # Vencido por el plazo desde la emisión (el de 72 h desde la firma se resuelve volviendo a firmar;
    # este no, porque la fecha de emisión del comprobante no cambia).
    def emission_expired?(now, emitted_at:) = !emitted_at.nil? && now > emitted_at + EMISSION_WINDOW

    def expiry_message(now, emitted_at:)
      if emission_expired?(now, emitted_at: emitted_at)
        "Venció el plazo de 120 h desde la emisión: ya no se puede transmitir. Inutilice el número y emita el comprobante de nuevo"
      else
        "Venció la ventana de 72 h desde la firma: vuelva a generar el documento"
      end
    end
  end
end

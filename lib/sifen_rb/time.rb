# frozen_string_literal: true

require "time"
require "tzinfo"

module SifenRb
  # Las fechas de los DE van en hora de Paraguay.
  TIME_ZONE = "America/Asuncion"

  def self.time_zone = @time_zone ||= TZInfo::Timezone.get(TIME_ZONE)

  # El mismo instante, expresado en hora de Paraguay.
  def self.local(time) = time_zone.to_local(time.to_time)

  # Medianoche (hora de Paraguay) de una fecha.
  def self.start_of_day(date) = time_zone.local_time(date.year, date.month, date.day)

  # Fecha y hora de una respuesta de SIFEN; sin zona horaria se toma como hora de Paraguay.
  def self.parse_time(value)
    return unless value

    return Time.iso8601(value) if value.match?(/(Z|[+-]\d{2}:?\d{2})\z/)

    parts = Date._parse(value)
    time_zone.local_time(*parts.values_at(:year, :mon, :mday, :hour, :min, :sec).map(&:to_i))
  rescue ArgumentError, TZInfo::PeriodNotFound
    nil
  end

  # Fecha de emisión (dFeEmiDE): la hora de carga si es del mismo día que la fecha del comprobante;
  # si no, el inicio de esa fecha. Se recalcula siempre igual, así el XML y el plazo de 120 h coinciden.
  def self.emission_time(date:, created_at:)
    created = local(created_at)
    created.to_date == date ? created : start_of_day(date)
  end
end

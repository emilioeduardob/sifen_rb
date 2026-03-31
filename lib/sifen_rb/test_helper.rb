# frozen_string_literal: true

require "json"

module SifenRb
  module TestHelper
    class << self
      def stub_submit!
        return if @active

        SifenRb::Client.class_eval do
          alias_method :submit_before_stub, :submit

          def submit(document)
            cdc = document.build_cdc(csc_key: @configuration.csc_key)
            Response.new(
              body: JSON.generate("dEstRes" => "Aprobado", "dCDC" => cdc),
              http_status: 200
            )
          end
        end
        @active = :submit
      end

      def stub_rejection!
        stub_submit! unless @active
        SifenRb::Client.class_eval do
          def submit(_document)
            Response.new(
              body: JSON.generate("dEstRes" => "Rechazado", "dMsgRes" => "Test rejection"),
              http_status: 200
            )
          end
        end
        @active = :reject
      end

      def reset!
        return unless @active

        SifenRb::Client.class_eval do
          alias_method :submit, :submit_before_stub
          remove_method :submit_before_stub
        end
        @active = nil
      end
    end
  end
end

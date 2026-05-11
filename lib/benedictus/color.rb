# frozen_string_literal: true

module Benedictus
  class Color
    CODES = {
      bold:   1,
      dim:    2,
      italic: 3,
      red:    31,
      green:  32,
      yellow: 33,
      blue:   34,
      cyan:   36
    }.freeze

    def initialize(enabled: true)
      @enabled = enabled
    end

    CODES.each_key do |style|
      define_method(style) do |text = nil|
        styled(text, [style])
      end
    end

    private

    def styled(text, styles)
      return Decorator.new(@enabled, styles) if text.nil?
      return text unless @enabled

      "\e[#{styles.map { |s| CODES.fetch(s) }.join(';')}m#{text}\e[0m"
    end

    class Decorator
      def initialize(enabled, styles)
        @enabled = enabled
        @styles  = styles
      end

      CODES.each_key do |style|
        define_method(style) do |text = nil|
          next self.class.new(@enabled, @styles + [style]) if text.nil?
          next text unless @enabled

          codes = (@styles + [style]).map { |s| CODES.fetch(s) }.join(";")
          "\e[#{codes}m#{text}\e[0m"
        end
      end
    end
  end
end

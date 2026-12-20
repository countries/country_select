# frozen_string_literal: true

module CountrySelect
  class CountryNotFoundError < StandardError; end

  module TagHelper
    unless respond_to?(:options_for_select)
      include ActionView::Helpers::FormOptionsHelper
      include ActionView::Helpers::Tags::SelectRenderer if defined?(ActionView::Helpers::Tags::SelectRenderer)
    end

    def country_option_tags
      # In Rails 5.2+, `value` accepts no arguments and must also be called
      # with parens to avoid the local variable of the same name
      # https://github.com/rails/rails/pull/29791
      selected_option = @options.fetch(:selected) do
        if self.method(:value).arity.zero?
          value()
        else
          value(@object)
        end
      end

      option_tags_options = {
        selected: selected_option,
        disabled: @options[:disabled]
      }

      if priority_countries.present?
        options_for_select_with_priority_countries(country_options, option_tags_options)
      else
        options_for_select(country_options, option_tags_options)
      end
    end

    private

    def locale
      @options.fetch(:locale, ::CountrySelect::DEFAULTS[:locale])
    end

    def priority_countries
      @options.fetch(:priority_countries, ::CountrySelect::DEFAULTS[:priority_countries])
    end

    def only_country_codes
      @options.fetch(:only, ::CountrySelect::DEFAULTS[:only])
    end

    def except_country_codes
      @options.fetch(:except, ::CountrySelect::DEFAULTS[:except])
    end

    def format
      @options.fetch(:format, ::CountrySelect::DEFAULTS[:format])
    end

    def country_options
      if only_country_codes.present?
        codes = only_country_codes & ISO3166::Country.codes
        sort = @options.fetch(:sort_provided, ::CountrySelect::DEFAULTS[:sort_provided])
        country_options_for(codes, sorted: sort)
      elsif ::CountrySelect::FORMATS[format].equal?(::CountrySelect::DEFAULT_FORMAT)
        allowed = if except_country_codes.present?
                    (ISO3166::Country.codes - except_country_codes).each_with_object({}) { |c, h| h[c] = true }
                  end
        all_country_options(allowed: allowed)
      else
        codes = ISO3166::Country.codes
        codes -= except_country_codes if except_country_codes.present?
        country_options_for(codes, sorted: true)
      end
    end

    def country_options_for(country_codes, sorted: true)
      I18n.with_locale(locale) do
        country_list = country_codes.map { |code_or_name| get_formatted_country(code_or_name) }
        sort_country_list!(country_list) if sorted
        country_list
      end
    end

    def all_country_options(allowed: nil)
      I18n.with_locale(locale) do
        locales_snapshot = ISO3166.configuration.locales.dup
        country_list = []

        ISO3166::Country.all do |code, data|
          next if allowed && !allowed.key?(code)

          if !code.is_a?(String)
            country_list << get_formatted_country(code)
            locales_snapshot = ISO3166.configuration.locales.dup
          else
            if ISO3166.configuration.locales != locales_snapshot
              ISO3166::Data.update_cache
              locales_snapshot = ISO3166.configuration.locales.dup
            end
            country_list << format_country(ISO3166::Country.new(data))
          end
        end

        sort_country_list!(country_list)
        country_list
      end
    end

    def sort_country_list!(country_list)
      country_list.sort_by! { |name, _|
        transliterated_name = I18n.transliterate(name.to_s)
        if transliterated_name.include?('?') # For languages that cannot be transliterated (e.g. languages with non-Latin scripts)
          [name, name] # If transliteration fails, duplicate the original name to maintain a consistent two-element array structure.
        else
          [transliterated_name, name]
        end
      }
    end

    def options_for_select_with_priority_countries(country_options, tags_options)
      sorted = @options.fetch(:sort_provided, ::CountrySelect::DEFAULTS[:sort_provided])
      priority_countries_options = country_options_for(priority_countries, sorted:)

      option_tags = priority_options_for_select(priority_countries_options, tags_options)

      priority_country_codes = priority_countries_options.map(&:second)
      tags_options[:selected] = Array(tags_options[:selected]).delete_if do |selected|
        priority_country_codes.include?(selected)
      end

      option_tags += "\n".html_safe + options_for_select(country_options, tags_options)

      option_tags
    end

    def priority_options_for_select(priority_countries_options, tags_options)
      options_for_select(priority_countries_options, tags_options) + "\n<hr>".html_safe
    end

    def get_formatted_country(code_or_name)
      country = ISO3166::Country.new(code_or_name) ||
                ISO3166::Country.find_country_by_any_name(code_or_name)

      raise(CountryNotFoundError, "Could not find Country with string '#{code_or_name}'") unless country.present?

      format_country(country)
    end

    def format_country(country)
      code = country.alpha2
      formatted_country = ::CountrySelect::FORMATS[format].call(country)

      if formatted_country.is_a?(Array)
        formatted_country
      else
        [formatted_country, code]
      end
    end
  end
end

# frozen_string_literal: true

require 'spec_helper'

require 'uri'
require 'action_view'
require 'country_select'

class Walrus
  attr_accessor :country_code
end

describe 'CountrySelect' do
  include ActionView::Helpers::TagHelper
  include ActionView::Helpers::FormOptionsHelper

  before do
    I18n.available_locales = [:en]
    I18n.locale = :en
    ISO3166.reset
  end

  let(:walrus) { Walrus.new }
  let!(:template) { ActionView::Base.new(ActionView::LookupContext.new([]), {}, nil) }

  let(:builder) do
    if defined?(ActionView::Helpers::Tags::Base)
      ActionView::Helpers::FormBuilder.new(:walrus, walrus, template, {})
    else
      ActionView::Helpers::FormBuilder.new(:walrus, walrus, template, {}, proc {})
    end
  end

  let(:select_tag) do
    <<-HTML.chomp.strip
      <select id="walrus_country_code" name="walrus[country_code]">
    HTML
  end

  it 'does not render FormBuilder options as HTML attributes' do
    form_builder = ActionView::Helpers::FormBuilder.new(
      :walrus, walrus, template,
      { skip_default_ids: false, allow_method_names_outside_object: false }
    )

    t = form_builder.country_select(:country_code)

    expect(t).to_not include('skip_default_ids')
    expect(t).to_not include('allow_method_names_outside_object')
  end

  it 'selects the value of country_code' do
    tag = options_for_select([['United States', 'US']], 'US')

    walrus.country_code = 'US'
    t = builder.country_select(:country_code)
    expect(t).to include(tag)
  end

  it 'uses the locale specified by I18n.locale' do
    I18n.available_locales = %i[en es]
    ISO3166.reset

    tag = options_for_select([['Estados Unidos', 'US']], 'US')

    walrus.country_code = 'US'
    original_locale = I18n.locale
    begin
      I18n.locale = :es
      t = builder.country_select(:country_code)
      expect(t).to include(tag)
    ensure
      I18n.locale = original_locale
    end
  end

  it 'falls back when given a country-specific locale' do
    I18n.available_locales = %i[en de de-AT]
    ISO3166.reset

    tag = options_for_select([%w[Deutschland DE]], 'DE')

    walrus.country_code = 'DE'
    original_locale = I18n.locale
    begin
      I18n.locale = :'de-AT'
      t = builder.country_select(:country_code)
      expect(t).to include(tag)
    ensure
      I18n.locale = original_locale
    end
  end

  it 'accepts a locale option' do
    I18n.available_locales = [:fr]
    ISO3166.reset

    tag = options_for_select([%w[États-Unis US]], 'US')

    walrus.country_code = 'US'
    t = builder.country_select(:country_code, locale: :fr)
    expect(t).to include(tag)
  end

  it 'accepts priority countries' do
    tag = options_for_select(
      [
        ['Denmark', 'DK'],
        ['Latvia', 'LV'],
        ['United States', 'US']
      ],
      selected: 'US'
    ) + "\n<hr>".html_safe

    walrus.country_code = 'US'
    t = builder.country_select(:country_code, priority_countries: %w[LV US DK])
    expect(t).to include(tag)
  end

  it 'priority countries are sorted by name by default' do
    tag = options_for_select(
      [
        ['Denmark', 'DK'],
        ['Latvia', 'LV'],
        ['United States', 'US']
      ],
      selected: 'US'
    ) + "\n<hr>".html_safe

    walrus.country_code = 'US'
    t = builder.country_select(:country_code, priority_countries: %w[LV US DK])
    expect(t).to include(tag)
  end

  it 'priority countries with `sort_provided: false` preserves the provided order' do
    tag = options_for_select(
      [
        ['Latvia', 'LV'],
        ['United States', 'US'],
        ['Denmark', 'DK']
      ],
      selected: 'US',
    ) + "\n<hr>".html_safe

    walrus.country_code = 'US'
    t = builder.country_select(:country_code, priority_countries: %w[LV US DK], sort_provided: false)
    expect(t).to include(tag)
  end

  it 'priority countries with `sort_provided: false` still sorts the non-priority countries by name' do
    tag = options_for_select(
      [
        ['Latvia', 'LV'],
        ['United States', 'US'],
        ['Denmark', 'DK']
      ]
    ) + "\n<hr>\n".html_safe + options_for_select(
      [
        ['Afghanistan', 'AF']
      ],
      selected: 'AF'
    )

    walrus.country_code = 'AF'
    t = builder.country_select(:country_code, priority_countries: %w[LV US DK], sort_provided: false)
    expect(t).to include(tag)
  end

  describe 'when selected options is not an array' do
    it 'selects only the first matching option' do
      tag = options_for_select([['United States', 'US'], ['Uruguay', 'UY']], 'US')
      walrus.country_code = 'US'
      t = builder.country_select(:country_code, priority_countries: %w[LV US])
      expect(t).to_not include(tag)
    end
  end

  describe 'when selected options is an array' do
    it 'selects all options but only once' do
      walrus.country_code = 'US'
      t = builder.country_select(:country_code,
                                 { priority_countries: %w[LV US ES], selected: %w[UY US] },
                                 multiple: true)
      expect(t.scan(options_for_select([['United States', 'US']], 'US')).length).to be(1)
      expect(t.scan(options_for_select([%w[Uruguay UY]], 'UY')).length).to be(1)
    end
  end

  describe 'when selected options is an array containing a priority country' do
    it 'does not modify the array passed as `selected`' do
      selected = %w[UY US]
      builder.country_select(:country_code, { priority_countries: %w[US], selected: selected }, multiple: true)
      expect(selected).to eq(%w[UY US])
    end

    it 'does not modify the array held by the model' do
      walrus.country_code = %w[UY US]
      builder.country_select(:country_code, { priority_countries: %w[US] }, multiple: true)
      expect(walrus.country_code).to eq(%w[UY US])
    end

    it 'accepts a frozen array' do
      t = builder.country_select(:country_code,
                                 { priority_countries: %w[US], selected: %w[UY US].freeze },
                                 multiple: true)
      expect(t.scan('selected="selected"').length).to be(2)
    end
  end

  it 'rejects a hash as a priority country' do
    country_data = {
      'alpha2' => 'US',
      'translations' => { 'en' => ['United States', 'US', { 'onmouseover' => 'alert(1)' }] }
    }

    expect {
      builder.country_select(:country_code, priority_countries: [country_data])
    }.to raise_error(CountrySelect::CountryNotFoundError)
  end

  it 'displays only the chosen countries' do
    options = [%w[Denmark DK], %w[Germany DE]]
    tag = builder.select(:country_code, options)
    walrus.country_code = 'US'
    t = builder.country_select(:country_code, only: %w[DK DE])
    expect(t).to eql(tag)
  end

  it 'discards some countries' do
    tag = options_for_select([['United States', 'US']])
    walrus.country_code = 'DE'
    t = builder.country_select(:country_code, except: ['US'])
    expect(t).to_not include(tag)
  end

  it 'countries provided in `only` are sorted by name by default' do
    t = builder.country_select(:country_code, only: %w[PT DE AR])
    order = t.scan(/value="(\w{2})"/).map { |o| o[0] }
    expect(order).to eq(%w[AR DE PT])
  end

  it 'countries provided in `only` with `sort_provided` to false keeps the order of the provided countries' do
    t = builder.country_select(:country_code, only: %w[PT DE AR], sort_provided: false)
    order = t.scan(/value="(\w{2})"/).map { |o| o[0] }
    expect(order).to eq(%w[PT DE AR])
  end

  context "when there is a default 'except' configured" do
    around do |example|
      old_value = CountrySelect::DEFAULTS[:except]
      example.run
      CountrySelect::DEFAULTS[:except] = old_value
    end

    it 'discards countries when configured to' do
      CountrySelect::DEFAULTS[:except] = ['US']

      tag = options_for_select([['United States', 'US']])
      walrus.country_code = 'DE'
      t = builder.country_select(:country_code)
      expect(t).to_not include(tag)
    end
  end

  context 'using old 1.x syntax' do
    it 'raises ArgumentError' do
      walrus.country_code = 'US'
      expect {
        builder.country_select(:country_code, %w[LV US DK])
      }.to raise_error(ArgumentError, 'Invalid syntax for country_select method. options must be a hash')
    end
  end

  it 'sorts unicode' do
    tag = builder.country_select(:country_code, only: %w[AX AL AF ZW])
    order = tag.scan(/value="(\w{2})"/).map { |o| o[0] }
    expect(order).to eq(%w[AF AX AL ZW])
  end

  it 'sorts non-Latin strings' do
    I18n.available_locales = [:ja]
    I18n.locale = :ja
    ISO3166.reset

    tag = builder.country_select(:country_code, only: %w[US CN JP KR])
    order = tag.scan(/value="(\w{2})"/).map { |o| o[0] }
    expect(order).to eq(%w[CN KR JP US])
  end

  describe 'custom formats' do
    it 'accepts a custom formatter' do
      CountrySelect::FORMATS[:with_alpha2] = lambda do |country|
        "#{country.common_name} (#{country.alpha2})"
      end

      tag = options_for_select([['United States (US)', 'US']], 'US')

      walrus.country_code = 'US'
      t = builder.country_select(:country_code, format: :with_alpha2)
      expect(t).to include(tag)
    end

    it 'accepts an array for formatter' do
      CountrySelect::FORMATS[:with_alpha3] = lambda do |country|
        [country.common_name, country.alpha3]
      end

      tag = options_for_select([['United States', 'USA']], 'USA')
      walrus.country_code = 'USA'
      t = builder.country_select(:country_code, format: :with_alpha3)
      expect(t).to include(tag)
    end

    it 'accepts an array for formatter + custom formatter' do
      CountrySelect::FORMATS[:with_alpha3] = lambda do |country|
        ["#{country.common_name} (#{country.alpha2})", country.alpha3]
      end

      tag = options_for_select([['United States (US)', 'USA']], 'USA')
      walrus.country_code = 'USA'
      t = builder.country_select(:country_code, format: :with_alpha3)
      expect(t).to include(tag)
    end

    it 'marks priority countries as selected only once' do
      CountrySelect::FORMATS[:with_alpha3] = lambda do |country|
        [country.common_name, country.alpha3]
      end

      tag = options_for_select([['United States', 'USA']], 'USA')
      walrus.country_code = 'USA'
      t = builder.country_select(:country_code, format: :with_alpha3, priority_countries: ['US'])
      expect(t.scan(Regexp.new(Regexp.escape(tag))).size).to eq 1
    end
  end

  it 'excludes custom registered countries by normalized registry key' do
    ISO3166::Data.register(alpha2: 'zz', iso_short_name: 'Zedland', translations: { 'en' => 'Zedland' })

    expect(builder.country_select(:country_code)).to include('Zedland')
    expect(builder.country_select(:country_code, except: ['ZZ'])).to_not include('Zedland')
  ensure
    ISO3166::Data.unregister('ZZ')
  end

  it 'loads lazy translations on cold cache when a formatter triggers locale loading' do
    original_available_locales = I18n.available_locales
    original_locale = I18n.locale
    I18n.available_locales = [:fr]
    I18n.locale = :fr
    ISO3166.reset

    CountrySelect::FORMATS[:common_name_only] = lambda(&:common_name)
    t = builder.country_select(:country_code, format: :common_name_only)
    expect(t).to include(options_for_select([['United States', 'US']]))

    ISO3166.reset
    CountrySelect::FORMATS[:local_name_only] = lambda(&:local_name)
    t_local = builder.country_select(:country_code, format: :local_name_only)
    expect(t_local).to include(options_for_select([%w[Deutschland DE]]))
  ensure
    CountrySelect::FORMATS.delete(:common_name_only)
    CountrySelect::FORMATS.delete(:local_name_only)
    I18n.available_locales = original_available_locales
    I18n.locale = original_locale
    ISO3166.reset
  end
end

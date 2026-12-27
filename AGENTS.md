# country_select gem codebase guide for AI coding agents

## What this is

`country_select` is a Rails gem providing a `country_select` form helper that renders an HTML `<select>` of ISO 3166-1 countries. The actual country data, names, and translations come entirely from the [`countries`](https://github.com/countries/countries) gem (`ISO3166::Country`) — this gem only handles option-tag generation, sorting, filtering, and formatting.

## Commands

```shell
bundle                       # install deps
bundle exec rake             # default task: runs the full RSpec suite
bundle exec rspec spec/country_select_spec.rb            # run one file
bundle exec rspec spec/country_select_spec.rb:42         # run one example by line
```

### Testing against multiple Rails versions

CI runs every combination of the Ruby and actionpack versions listed in `.github/workflows/test.yml`. To reproduce a specific combo locally, point `BUNDLE_GEMFILE` at one of the `gemfiles/*.gemfile` files:

```shell
BUNDLE_GEMFILE=gemfiles/actionpack-8.0.gemfile bundle install
BUNDLE_GEMFILE=gemfiles/actionpack-8.0.gemfile bundle exec rake
```

The `gemfiles/*` lockfiles are generated, not hand-edited — regenerate them with `rake update_gemfiles` (or the loop in README.md) after changing gemspec dependencies. CI only uses these lockfiles, not the root `Gemfile.lock`, so run the specs locally after changing that one.

While the lockfiles use `nokogiri` 1.19.x, update them with Ruby 4.0 or older. On Ruby 4.1, Bundler drops the precompiled `nokogiri` builds from the lockfile, because 1.19.x has none for 4.1, and every install then has to compile it.

### Changing the test matrix

The "Require tests on master" ruleset on GitHub lists each CI job by name, e.g. `build (3.4, 8.0)`. When the matrix changes, an admin must update that list too, or PRs will wait forever for jobs that no longer run. For the same reason, don't add `paths-ignore` to the workflow's `pull_request` trigger.

## Architecture

`lib/country_select.rb` requires four pieces in order. The load happens by monkey-patching ActionView, so requiring the gem is enough to register the helper — there is no Railtie.

- **`country_select_helper.rb`** — the integration seam. It reopens `ActionView::Helpers` to add `country_select` to both `FormBuilder` (the `f.country_select` form-builder form) and `FormOptionsHelper` (the bare `country_select(object, method, ...)` form), and defines `Tags::CountrySelect < Base` which wires Rails' tag machinery to the option-generation logic.

- **`tag_helper.rb`** — `CountrySelect::TagHelper`, the core logic, mixed into the tag class. `country_option_tags` is the entry point. Key behaviors to preserve:
  - Country codes come from `ISO3166::Country.codes`; `only`/`except` filter that list. `priority_countries` is a separate input that they don't affect: those countries go in the top block, and also stay in the main list unless filtered out of it.
  - Sorting is locale-aware: names are transliterated via `I18n.transliterate` before comparison, with a fallback that detects failed transliteration (a `?` in the result) for non-Latin scripts. All name resolution runs inside `I18n.with_locale(locale)`.
  - `priority_countries` are rendered as a separate block at the top, separated by an `<hr>`, and de-duplicated out of the `selected` set so a selected priority country isn't double-selected in the main list. Build a new array for this: `selected` may belong to the caller or be the model's own attribute, so never modify it in place.
  - The `value`/`value(@object)` arity dance in `country_option_tags` is a deliberate Rails 5.2+ compatibility shim — don't "simplify" it.
  - `get_formatted_country` resolves a code or name to an `ISO3166::Country`, raising `CountrySelect::CountryNotFoundError` if unknown. A Hash must also raise: `ISO3166::Country.new` accepts one as raw country data, which would let unvalidated input set arbitrary HTML attributes on the option tag.
  - Don't cache countries or take a snapshot of `ISO3166::Data` here. Formatters such as `common_name` and `local_name` can load more locales partway through a render, and a snapshot would miss those names. `countries` handles its own caching.

- **`formats.rb`** — `CountrySelect::FORMATS`, a mutable hash of `:name => lambda(country)`. The `:default` lambda picks the translated name, then `common_name`, then `iso_short_name`. Apps register custom formatters by adding keys here in an initializer. A lambda returning an Array customizes `[text, value, html_attrs]`; returning a String customizes only the option text (value stays the alpha2 code).

- **`defaults.rb`** — `CountrySelect::DEFAULTS`, a mutable hash. The options listed there are read via `@options.fetch(key, DEFAULTS[key])`, so apps override gem-wide behavior by mutating this hash in an initializer. `selected` and `disabled` don't read from it.

The `FORMATS` and `DEFAULTS` constants are intentionally mutable (whitelisted in `.rubocop.yml` for `Style/MutableConstant`) — this is the public configuration API, not an oversight.

## Conventions

- `country_code` (alpha2, e.g. `"US"`) is the canonical stored value; localized names are display-only and may change, so never persist them.
- All Ruby files use `# frozen_string_literal: true`.
- See `UPGRADING.md` for the breaking changes between major versions (notably the 1.x → 2.x move to alpha2 codes as values).
- Dropping end-of-life Ruby or Rails versions happens in minor releases, and dropping a major version of `countries` in major releases. See [Versioning](README.md#versioning).
- Update this file in the same PR as the change that makes it out of date.

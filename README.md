# Recording Studio Location

Recording Studio Location stores a physical place as a normal Recording Studio recordable.

A location can sit under whatever host recordable a product allows: a press kit, a business, an event, a person, or anything else. Those meanings belong to the parent recording. This gem does not add business, event, or press-kit models. Maps stay out. Geocoding is optional and only runs when you call it.

## What you get

- gem name: `recording_studio_location`
- engine: `RecordingStudioLocation`
- recordable: `RecordingStudio::Location::Location`
- capability: `:location`, opted in with `RecordingStudio::Capabilities::Location.to`
- optional coordinates and a permissive address
- optional `title`, `location_type`, and `icon`
- `display_name`, `full_address`, `coordinates`, and `resolved_icon`
- optional `geocode!` / `reverse!` when a host assigns a geocoder
- optional place search (`#search` / `#details`) behind engine JSON endpoints
- Recording Studio API named lookups (`location_geocode`, `location_reverse`) when that gem is loaded
- FlatPack form fields, a search helper, and a read-only display partial

```text
Recording Studio
└── reusable Location recordable
      ├── structured place/address data
      ├── optional coordinates
      ├── formatting helpers
      ├── reusable edit UI
      └── reusable display UI
```

Several locations under one parent are several Location recordings. Order them with Recording Studio Orderable if a product needs a sequence. Access, publishing, and attachments stay in those addons.

## Installation

```ruby
gem "recording_studio", ">= 7.1", "< 8.0"
gem "recording_studio_location"
gem "flat_pack", ">= 0.1.315"
```

```bash
bin/rails generate recording_studio_location:install
bin/rails generate recording_studio_location:migrations
bin/rails db:migrate
```

The install generator mounts `RecordingStudioLocation::Engine` and copies an initializer. The migrations generator copies `recording_studio_locations` into the host application. The host database owns the table.

Keep `config.require_recordable_declarations = true`.

## Enable it on a parent

Location is not a root recordable. It does not list host models such as `PressKit` or `Business`. Register the type, then enable `:location` on each recordable that may contain a place. Recording Studio derives the allowed parents from that capability.

```ruby
RecordingStudio.configure do |config|
  config.recordable_types = [
    "Workspace",
    "Folder",
    "RecordingStudio::Location::Location"
  ]
  config.require_recordable_declarations = true
end

class Workspace < ApplicationRecord
  recording_studio_recordable label: "Workspace", plural_label: "Workspaces", root: true

  include RecordingStudio::Capabilities::Location.to
end
```

The engine also registers `RecordingStudio::Location::Location` after the host initializers load. Enabling the capability is what makes a parent legal. A type without `:location` cannot contain a Location, and a Location cannot be a root.

```ruby
root = RecordingStudio.create_root_recording!(workspace, actor: Current.actor)

recording = root.record(RecordingStudio::Location::Location) do |location|
  location.title = "Office HQ"
  location.location_type = "office"
  location.name = "Melbourne Convention Centre"
  location.locality = "Melbourne"
  location.region = "Victoria"
  location.country_code = "AU"
end

recording.recordable.display_name
# => "Office HQ"
```

A second place is another `record` call on the same parent. Nothing in this gem models "multiple locations" as its own object.

Revising a location uses Recording Studio's snapshot history:

```ruby
root.revise(recording) do |location|
  location.postal_code = "3006"
end
```

## Fields

| Column | Notes |
| --- | --- |
| `title` | Optional. A short user label, "Office HQ". Max 80 characters. |
| `location_type` | Optional. A key from `config.location_types` (`office`, `home`, `venue`, `other`). |
| `icon` | Optional FlatPack icon name. Stored only when `icon_mode` is `:choose`. |
| `name` | Optional venue or place name the search fills, "Melbourne Convention Centre". |
| `address_line_1`, `address_line_2` | Optional street lines. |
| `locality` | City, suburb, or town. |
| `region` | State, province, or region. |
| `postal_code` | Optional. |
| `country_code` | A code on the built-in country list, such as `AU` or `XK`. Stored as the code, not the country name. Blank is allowed. |
| `latitude` | Optional decimal, precision 10 scale 7. |
| `longitude` | Optional decimal, precision 11 scale 7. |

A location is valid with any subset of these. `Melbourne, Victoria, Australia` is enough. Coordinates alone are enough. A full street address is not required. Existing rows stay valid: the new columns are nullable.

`location_type` must be a configured key when present. `icon` must be in `allowed_icons` when present. `country_code`, when present, must be two letters and a key on the built-in country list. Blank is valid. A saved code is checked again only when that field changes. Latitude must be between -90 and 90, and longitude between -180 and 180, when present. One coordinate without the other is stored, but `coordinates` returns nil until both exist.

Indexes: `country_code`, `locality`, and `name`. There is no PostGIS column and no radius search.

## Formatting

```ruby
location.display_name
# "Office HQ"                     when title is present
# "Melbourne Convention Centre"   when name is present
# "Fitzroy, Victoria, Australia"

location.resolved_icon
# "building-office"               type icon when icon_mode is :type
# "star"                          stored icon when icon_mode is :choose
# "map-pin"                       default_icon otherwise

location.full_address
# "12 Smith Street, Fitzroy VIC 3065, Australia"

location.coordinates
# [-37.798, 144.978]
# nil unless both latitude and longitude are present
```

`display_name` prefers `title`, then `name`, then locality, region, and country, then a street line, then coordinates. Blank pieces are dropped, so you do not get `", , Australia"`.

`resolved_icon` is stored icon, then the type's icon, then `default_icon`. A type or icon later removed from config does not raise.

`full_address` joins the street lines, then locality, region, and postal code as one segment, then the country name. It is a simple formatter, not a country-specific postal layout.

Country names come from a built-in list. A code on the list is shown as its name. A saved code that is not on the list is shown as the code.

`recordable_name` returns `display_name`, so Recording Studio's recording label follows the same text.

## UI

Two edit helpers. Both put Title and Type above the venue search or address fields. Pass `title: false`, `location_type: false`, or `icon: false` to hide those controls. The icon picker only renders when `icon_mode` is `:choose`.

```erb
<%= form_with model: location, url: location_path(recording), method: :patch do |form| %>
  <%= recording_studio_location_fields(form) %>
  <%= recording_studio_location_fields(form, title: false, location_type: false) %>
<% end %>
```

The partial is `recording_studio_location/locations/fields`. It uses FlatPack TextInput, RadioGroup, Select, NumberInput, and Button. Type and (in `:choose` mode) icon are RadioGroup `variant: :inline` — real radios drawn as icon + label buttons. Coordinates sit last and are marked optional.

Search is a separate helper. The field is labelled Location. It looks like FlatPack Search: leading magnifying-glass, search tokens, no chevron. The user types a place or address and picks a result. After a pick, search hides and the summary shows. Address fields stay collapsed. Edit address opens them. Add address manually still opens them from the empty state. Clear brings search back. The nine inputs remain in the form when collapsed. When a search returns no results, the dropdown offers Add address manually. The same action is a button under the search in the empty state. Either one opens the address fields and focuses the first input. Title, type, and icon stay above the search. The address fields are inline, so this helper works on a full page and inside a host modal. A saved or picked place shows a summary with Clear location and Edit address. Clear empties the venue and address fields, including coordinates, and does not clear title, type, or icon. Hosts choose which helper to render.

```erb
<%= recording_studio_location_search_fields(form) %>
<%= recording_studio_location_search_fields(form, lookup: :address) %>
<%= recording_studio_location_search_fields(form, title: false, location_type: false, icon: false) %>
```

`lookup:` overrides `config.lookup_depth` for that form (`:full` by default, or `:address` for a cheaper address-only pick).

When no searchable adapter is configured, `recording_studio_location_search_fields` silently renders the full form.

Read-only display:

```erb
<%= recording_studio_location_display(location) %>
```

The display prints the address when it adds detail beyond the page title and venue name. It does not print coordinates. Pass `map: true` to render the pin preview in column 1 of a two-column grid when a map adapter is configured and both coordinates are present:

```erb
<%= recording_studio_location_display(location, map: true) %>
```

The engine includes these helpers on Action Controller. Interface copy lives under
`recording_studio.location.*` in the gem's `config/locales/en.yml`. Nested gem
keys go through `RecordingStudio.t` (via `RecordingStudioLocation::Copy` /
`recording_studio_location_t`) so a missing active-locale value falls back to
loaded English (host overrides included), then the caller's `default:`, then the
gem-shipped English table registered at boot. Hosts may still override with the
deprecated top-level `recording_studio_location.*` keys; a host legacy key wins
when present and resolves through plain `I18n.t` (main's `default:` chain), not
`RecordingStudio.t`. A missing `_html` key with an interpolating or Array caller
`default:` is stricter than view `t` (escaped, html_safe). A plain default with
no interpolation is returned as a plain (non-html_safe) String, so views will
escape it.

## Maps, geocoding, and search

Saving a location never contacts a network service. The map pin is a separate adapter from geocoding. It renders only when both coordinates are present (after a pick, after typing lat/long, or on a saved place). No coordinates means no map and no map network request.

Leave credentials unset and `RecordingStudio::Location.geocoder` stays nil. `geocode!` / `reverse!` raise `Missing`. The search helper falls back to the full form. Leave `config.map` unset and the search helper shows no map.

To turn search and geocoding on, put the provider and key in Rails credentials:

```yaml
recording_studio_location:
  geocoder:
    provider: google
    api_key: "..."
```

Enable Places API (New) on that key as well as the Geocoding API if you want as-you-type search. Place search and full place details call Places API (New). `geocode`, `reverse`, and `details` with `depth: :address` stay on the Geocoding API. The geocoding API key never goes to the browser. Engine endpoints (`GET /recording_studio_location/searches` and `GET /recording_studio_location/places`) proxy the adapter after a logged-in user check. Recording Studio API exposes geocode and reverse as named endpoints. Place search and place details stay off that API so MCP does not call the paid geocoder.

```ruby
RecordingStudioLocation.configure do |config|
  config.geocoder = RecordingStudioLocation::Geocoder.from_rails_credentials
  config.map = RecordingStudioLocation::Map.from_rails_credentials
  config.lookup_depth = :full # or :address
  # config.authenticate = ->(controller) { controller.authenticate_user! }
end
```

### Map adapters

`config.map` is independent of `config.geocoder`. A host can search with Google and preview with OpenStreetMap, or skip the map entirely.

**Google Maps Embed** (first built-in, interactive pan/zoom and a pin). Enable Maps Embed API. Put a **browser** key in credentials, restricted by HTTP referrer. Do not reuse the server Geocoding/Places key.

```yaml
recording_studio_location:
  geocoder:
    provider: google
    api_key: "SERVER_KEY"
  map:
    provider: google
    browser_api_key: "BROWSER_KEY"
```

The browser key appears in the iframe URL. Restrict it to your host origins. ENV: `RECORDING_STUDIO_LOCATION_MAP_PROVIDER` and `RECORDING_STUDIO_LOCATION_MAP_BROWSER_API_KEY`.

**OpenStreetMap export embed** (keyless). No key, no extra JavaScript library. The iframe loads osm.org’s embed (this gem does not fetch tiles). Fine for dummy/dev and moderate traffic. Heavy production use should follow OSM tile policy or switch to Google Embed.

```ruby
config.map = RecordingStudioLocation::Map.build(provider: "open_street_map")
```

Maps JavaScript API and Static Maps were not chosen as the default: JS API is a heavier SDK and easier to turn into a keyboard trap; Static Maps still needs a key in the image URL or a new proxy endpoint, and is not pannable. Either can be registered later as an adapter.

The preview is an iframe with a title, `tabindex="-1"` so it is not a tab stop, FlatPack radius/border tokens, full field width, and a fixed height. Hosts may need `frame-src` CSP for the provider origin.

Register another class with `RecordingStudioLocation::Map.register("mapbox", MyAdapter)` or assign `config.map = MyAdapter.new(...)`. `#preview` must return a `Map::Preview` with a `url_template` using `{lat}` / `{lng}` (and `{west}` `{south}` `{east}` `{north}` if needed).

`lookup_depth` `:full` (default) loads venue name, address, and coordinates on pick. `:address` is cheaper and skips venue name. Override one form with `recording_studio_location_search_fields(form, lookup: :address)`.

Optional ENV overrides: `RECORDING_STUDIO_LOCATION_GEOCODER_PROVIDER` and `RECORDING_STUDIO_LOCATION_GEOCODER_API_KEY`. Assign any adapter that implements the surface: `#geocode`, `#reverse`, `#search`, `#details`, `#attribution`, `#capabilities`. Google is the first built-in. `RecordingStudioLocation::Geocoder::Fake` is for tests and the dummy app. Register another class with `RecordingStudioLocation::Geocoder.register("mapbox", MyAdapter)` or assign `config.geocoder = MyAdapter.new(...)`.

A pick fills the form fields from `#details`. Users can still edit or clear anything, including coordinates. Nothing is geocoded on save.

Call the bang methods inside `record` or `revise` when you want explicit forward/reverse geocoding. They apply attributes in memory and do not write Recording rows themselves.

```ruby
root.record(RecordingStudio::Location::Location) do |location|
  location.address_line_1 = "12 Smith Street"
  location.locality = "Fitzroy"
  location.region = "VIC"
  location.country_code = "AU"
  location.geocode!
end

root.revise(recording) do |location|
  location.reverse!
end
```

- `geocode!` sets latitude and longitude only. Address fields stay as the host typed them.
- `reverse!` fills blank address fields from the result. Non-blank fields stay put unless you pass `force: true`.
- Coordinates do not change on reverse.
- Missing adapter, blank query, no result, and provider errors raise.
- `#search` returns `[]` for unknown queries. It does not raise `NotFound`.

Tests should use `RecordingStudioLocation::Geocoder::Fake`. Do not hit a live provider from CI.

### Custom adapters

```ruby
class PhotonAdapter < RecordingStudioLocation::Geocoder::Adapter
  def search(query, **)
    # return Array<RecordingStudioLocation::Geocoder::Candidate>
  end

  def details(id, depth: :full, **)
    # return RecordingStudioLocation::Geocoder::Result
  end

  def geocode(query_or_location); end
  def reverse(latitude, longitude); end

  def attribution
    RecordingStudioLocation::Geocoder::Attribution.new(text: "© OpenStreetMap contributors")
  end

  def capabilities
    { search: true, details: true, lookup_depths: %i[full address] }
  end
end

RecordingStudioLocation.configure do |config|
  config.geocoder = PhotonAdapter.new(base_url: ENV.fetch("PHOTON_URL"))
end
```

Keep provider-specific HTTP and attribution inside the adapter. The search UI and engine endpoints only talk to this interface.

## Configuration

```ruby
RecordingStudioLocation.configure do |config|
  config.geocoder = RecordingStudioLocation::Geocoder.from_rails_credentials
  config.map = RecordingStudioLocation::Map.from_rails_credentials
  config.lookup_depth = :full
  config.register_api_endpoints_on = :all
  config.location_types = {
    office: {label: "Office", icon: "building-office"},
    home: {label: "Home", icon: "home"},
    venue: {label: "Venue", icon: "map-pin"},
    other: {label: "Other", icon: "map-pin"}
  }
  config.icon_mode = :type
  config.allowed_icons = %w[home building-office map-pin star briefcase]
  config.default_icon = "map-pin"
end
```

`register_api_endpoints_on` chooses which Recording Studio APIs receive
`location_geocode` and `location_reverse`. `:all` is the default and registers
both endpoints on every API. A list of API names registers both only on those
APIs. `false` or `[]` registers neither. Use the same name you pass to
`RecordingStudioApi` `config.api`. The built-in API is `public`. `"all"` matches
`:all`. Location reads the setting when it registers the endpoints. A later
change adds the endpoints to an API you add to the list. Endpoints already
registered stay in place.

Those identity values are the defaults. Type labels go through i18n
`recording_studio.location.location_types.*`. The config `label` is the fallback
for custom keys (and when neither namespace has a translation).

### Interface text

Static labels, placeholders, help text, search chrome, map titles, and
validation messages in this gem resolve through `RecordingStudio.t` under
`recording_studio.location` in `config/locales/en.yml` (errors under
`recording_studio.location.errors.*`). English only ships with the gem. Lookups
prefer a host-defined deprecated `recording_studio_location.*` key when present,
then the nested gem key with English fallback (loaded `:en`, then caller
`default:`, then the registered shipped table). Hosts override by defining the
same nested keys in their own `config/locales`.

`icon_mode`:

| Value | Form | Stored `icon` | Display |
| --- | --- | --- | --- |
| `:type` (default) | No picker | Left blank | Type icon, then `default_icon` |
| `:choose` | RadioGroup from `allowed_icons` | The picked name | Stored icon, then type, then default |
| `:none` | No picker | Left blank | No icon |

Picking a type in `:choose` mode checks that type's icon radio. Type and icon both use FlatPack RadioGroup `variant: :inline`.

Strong params, duplication, and JSON payloads should include the three columns. Use `RecordingStudio::Location.permitted_attributes` and `location.api_payload` (attributes plus `resolved_icon`, `display_name`, `full_address`, and `coordinates`). Recording Studio's `duplicate_recordable` copies them with the rest of the row.

`config/recording_studio_location.yml` is loaded when the host has one. Unknown keys are ignored. Do not put the API key in YAML.

## Dummy app

`test/dummy` is a host, not a location product. Sign in as `admin@admin.com` / `Password`.

- `/` shows the seeded Melbourne Convention Centre recording under Studio Workspace
- `/locations/new` uses the search helper, with Title and Type above Location. Add `?icon_mode=choose` to try the icon picker. Without a live key the dummy assigns `Geocoder::Fake.demo` so you can type "melbourne" or "fitzroy". After a pick, the field shows the place name; the summary X clears the venue, not the title. Local dummy also assigns the OpenStreetMap map adapter so a pin appears after a pick
- `/locations/:id` uses the read-only display with `map: true` and names the parent recording

Workspace and Folder enable `:location`. Page does not, so a Location cannot be recorded under a Page.

## Composition

Use the same Location class under any recordable that enables the capability:

```text
Business
└── Location

PressKit
└── Location

Event
└── Location
```

Those parent classes live in the host or in another addon. They are not part of this gem.

Pair Location with the rest of Recording Studio when you need it:

- Accessible for who can see the recording
- Orderable when sibling places need a position
- Attachable for photos
- Publishable for a public page

Location does not reimplement those behaviors.

## JSON API and MCP

When Recording Studio API `>= 1.1, < 2.0` is loaded, this gem registers two named lookups on each API that `config.register_api_endpoints_on` allows. The default `:all` registers both on every API. Location is not an API recordable type. Each path `:id` is a Location recording (`recordable_type`) with `required_role: :edit`. MCP hosts that wrap that API see the named endpoint tools. Both use the OpenAPI tag `Location`. The summaries are `Look up coordinates` and `Fill address from coordinates`. Place search and place details stay on the HTML engine only.

| Name | Verb | Path | Access |
| --- | --- | --- | --- |
| `location_geocode` | POST | `/recording_studio_api/api/v1/location/geocode/:id` | `:edit` on the location |
| `location_reverse` | POST | `/recording_studio_api/api/v1/location/reverse/:id` | `:edit` on the location |

`:id` is the Location recording id returned when the location was created or listed. `location_geocode` reads the saved address (`address_line_1`, `address_line_2`, `locality`, `region`, `postal_code`, `country_code`) and writes latitude and longitude only. Save an address first. `location_reverse` reads saved latitude and longitude and fills blank address fields. Existing address text stays unless `force` is true. Save both coordinates first. Each call needs edit access, uses the host geocoder, and may cost money. The write is a new revision, so the previous coordinates or address stay in history.

Both return the recording fields `id`, `type`, `parent_id`, `root_id`, `created_at`, and `updated_at`, merged with `api_payload` (`title`, `location_type`, `icon`, `name`, the address fields, `latitude`, `longitude`, `resolved_icon`, `display_name`, `full_address`, and `coordinates`). `latitude` and `longitude` are numbers, or null when absent. With no geocoder configured, the response is `invalid_input` and the message is `Assign RecordingStudio::Location.geocoder before geocoding`. That failure is `Missing`. A blank address, or a reverse call that is missing a coordinate, is also `invalid_input`. A lookup that finds nothing is `not_found`. That failure is `NotFound`.

Recording Studio API scopes `:id` to a Location recording and checks edit access before the handler runs. Handlers read `context.recording`. Google HTTP stays in the geocoder adapter. A second gem that registers the same endpoint name raises. A foreign id, another recordable type, or a trashed location is 404.

Install Recording Studio API in the host if you want the JSON surface:

```bash
bin/rails generate recording_studio_api:install
bin/rails generate recording_studio_api:migrations
bin/rails db:migrate
```

Turn on `:api_access_point` on roots that should hold API clients, and add `RecordingStudioApi::ApiClient` to `access_actor_types`. Recording Studio MCP needs no extra Location code.

## Development

Engine internals for install, config, migrations, and local setup live in `docs/recording_studio_location/`.

The dummy app pins Recording Studio `v7.17.0`, Accessible `v0.70.0`, Root Switchable `v0.22.1`, Metrics `v0.11.1`, Trashable `v1.3.4`, Cache `v0.10.0`, Recording Studio API `v1.33.0`, Admin `v2.34.1`, Orderable `v0.12.4`, Logs `v0.9.0`, Moveable `v6.1.1`, Icons `v0.5.0`, and FlatPack `0.5.42`. Location is `0.17.0`. The dummy copies core migrations `20261114090000_add_root_recording_id_to_recording_studio_events` and `20261116120000_add_recording_studio_events_timeline_index`, and Recording Studio API `20261117000024_add_owner_to_recording_studio_api_api_clients`. It does not copy the Recording Studio 7.4, 7.5, or 7.7 migrations. `RecordingStudio.root_recording_for` only finds a root. Seeds call `create_root_recording!`.

Dummy credentials (`test/dummy/config/credentials.yml.enc`) are encrypted with the shared RecordingStudio_* development master key. Set `RAILS_MASTER_KEY` or put that key in `test/dummy/config/master.key` (gitignored). Keep the encrypted file; do not generate a per-repo dummy key.

```bash
bundle exec rubocop
bundle exec rake app:test
```

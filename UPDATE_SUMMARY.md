# Recording Studio Location

`recording_studio_location` stores a physical place as a normal Recording Studio recordable.

- Gem: `recording_studio_location` (`RecordingStudioLocation`)
- Recordable: `RecordingStudio::Location::Location` (not a root)
- Capability: `:location`, opted in with `RecordingStudio::Capabilities::Location.to`
- Optional address fields, `country_code` from the built-in country list, and nullable latitude/longitude
- Helpers: `display_name`, `full_address`, `coordinates`, `resolved_icon`
- Optional `title`, `location_type`, and `icon`
- FlatPack form fields, a progressive search helper (summary when a place is selected, address fields on demand), and a read-only display partial
- Optional geocoder/search adapter (Google built-in, Fake for tests), `geocode!` / `reverse!`, plus `#search` / `#details`
- Gemspec: `add_dependency "recording_studio", ">= 7.1", "< 8.0"` and `flat_pack >= 0.1.315`
- Dummy GitHub pins: Recording Studio `v7.17.0`, Accessible `v0.70.0`, Root Switchable `v0.22.1`, Metrics `v0.11.1`, Trashable `v1.3.4`, Cache `v0.10.0`, Recording Studio API `v1.33.0`, Admin `v2.34.1`, Orderable `v0.12.4`, Logs `v0.9.0`, Moveable `v6.1.1`, Icons `v0.5.0`, FlatPack `0.5.42`
- Location is `0.17.0`

Installing the gem does not enable Location on every type. Enable `:location` on each parent that may contain a place.

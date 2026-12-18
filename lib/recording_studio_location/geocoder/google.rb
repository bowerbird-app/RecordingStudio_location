# frozen_string_literal: true

module RecordingStudioLocation
  module Geocoder
    class Google < Adapter
      GEOCODE_ENDPOINT = "https://maps.googleapis.com/maps/api/geocode/json"
      AUTOCOMPLETE_ENDPOINT = "https://places.googleapis.com/v1/places:autocomplete"
      AUTOCOMPLETE_FIELD_MASK = %w[
        suggestions.placePrediction.placeId
        suggestions.placePrediction.text.text
        suggestions.placePrediction.structuredFormat.mainText.text
      ].join(",")
      PLACE_ENDPOINT = "https://places.googleapis.com/v1/places"
      PLACE_FIELD_MASK = "id,displayName,formattedAddress,addressComponents,location"
      ATTRIBUTION_TEXT = "Powered by Google"

      def initialize(api_key:, http: nil)
        super()
        key = api_key.to_s.strip
        raise QueryError, "Geocoder api_key is missing" if key.empty?

        @client = Http.new(api_key: key, http: http)
      end

      def geocode(query_or_location)
        query = Query.from(query_or_location)
        raise QueryError, "Geocoding needs an address" if query.empty?

        geocode_lookup(address: query)
      end

      def reverse(latitude, longitude)
        raise QueryError, "Reverse geocoding needs latitude and longitude" if latitude.nil? || longitude.nil?

        geocode_lookup(latlng: "#{latitude},#{longitude}")
      end

      def search(query, session: nil, **)
        input = query.to_s.strip
        return [] if input.empty?

        payload = @client.post_json(
          AUTOCOMPLETE_ENDPOINT,
          autocomplete_body(input, session),
          field_mask: AUTOCOMPLETE_FIELD_MASK
        )
        AutocompleteMapper.new(payload).candidates
      end

      def details(id, depth: LookupDepth::DEFAULT, session: nil, **)
        place_id = id.to_s.strip
        raise QueryError, "Place lookup needs an id" if place_id.empty?

        case LookupDepth.normalize(depth)
        when LookupDepth::ADDRESS
          geocode_lookup(place_id: place_id)
        else
          place_details(place_id, session: session)
        end
      end

      def attribution
        Attribution.new(text: ATTRIBUTION_TEXT)
      end

      def capabilities
        {
          search: true,
          details: true,
          lookup_depths: LookupDepth::VALUES.dup
        }
      end

      private

      def geocode_lookup(params)
        payload, uri = request(GEOCODE_ENDPOINT, params)
        @client.assert_ok!(payload, uri)
        GeocodeMapper.new(payload).result
      end

      def place_details(place_id, session:)
        payload = @client.get_place(
          "#{PLACE_ENDPOINT}/#{URI.encode_www_form_component(place_id)}",
          place_session(session),
          field_mask: PLACE_FIELD_MASK
        )
        DetailsMapper.new(payload).result
      end

      def autocomplete_body(input, session)
        body = { input: input }
        body[:sessionToken] = session if session.present?
        body
      end

      def place_session(session)
        session.present? ? { sessionToken: session } : {}
      end

      def request(endpoint, params)
        uri = @client.request_uri(endpoint, params)
        payload = @client.get(endpoint, params)
        [payload, uri]
      end
    end
  end
end

require "recording_studio_location/geocoder/google/http"
require "recording_studio_location/geocoder/google/address_components"
require "recording_studio_location/geocoder/google/mappers"

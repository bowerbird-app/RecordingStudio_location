# frozen_string_literal: true

module RecordingStudioLocation
  module Geocoder
    class Google
      class GeocodeMapper
        def initialize(payload)
          @payload = payload
          @place = Array(payload["results"]).first
        end

        def result
          raise NotFound, "Geocoding returned no results" if @place.nil?

          Result.new(**mapped_attributes)
        end

        private

        def mapped_attributes
          geometry.merge(AddressComponents.new(@place["address_components"]).to_h).merge(
            formatted_address: @place["formatted_address"],
            raw: @payload
          )
        end

        def geometry
          location = @place.dig("geometry", "location") || {}
          { latitude: location["lat"], longitude: location["lng"] }
        end
      end

      class AutocompleteMapper
        def initialize(payload)
          @payload = payload
        end

        def candidates
          return [] unless @payload.is_a?(Hash)

          Array(@payload["suggestions"]).filter_map { |suggestion| candidate_for(suggestion) }
        end

        private

        def candidate_for(suggestion)
          prediction = suggestion.is_a?(Hash) ? suggestion["placePrediction"] : nil
          label, id = prediction_label_and_id(prediction)
          return if label.nil?

          name = prediction.dig("structuredFormat", "mainText", "text")
          Candidate.new(id: id, label: label, name: name, raw: prediction)
        end

        def prediction_label_and_id(prediction)
          return unless prediction.is_a?(Hash)

          label = prediction.dig("text", "text").to_s.strip
          id = prediction["placeId"].to_s.strip
          return if label.empty? || id.empty?

          [label, id]
        end
      end

      class DetailsMapper
        def initialize(payload)
          @payload = payload
          @place = payload if payload.is_a?(Hash) && !payload.key?("error")
        end

        def result
          raise NotFound, "Place lookup returned no results" if @place.nil?

          Result.new(**mapped_attributes)
        end

        private

        def mapped_attributes
          geometry.merge(AddressComponents.new(@place["addressComponents"]).to_h).merge(
            name: @place.dig("displayName", "text").to_s.strip.presence,
            formatted_address: @place["formattedAddress"],
            raw: @payload
          )
        end

        def geometry
          location = @place["location"] || {}
          { latitude: location["latitude"], longitude: location["longitude"] }
        end
      end
    end
  end
end

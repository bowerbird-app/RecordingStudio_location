# frozen_string_literal: true

require "json"
require "net/http"
require "openssl"
require "timeout"
require "uri"

module RecordingStudioLocation
  module Geocoder
    class Google
      # Places API (New) call handed to the injectable http hook. No API key.
      class PlacesRequest
        attr_reader :verb, :uri, :field_mask, :body

        def initialize(verb:, uri:, field_mask:, body: nil)
          @verb = verb
          @uri = uri
          @field_mask = field_mask
          @body = body
        end

        def path
          uri.path
        end

        def query
          uri.query
        end
      end

      # Places API (New) POST and GET. The API key is added as X-Goog-Api-Key
      # on the real Net::HTTP request only.
      class PlacesExchange
        def initialize(api_key:, http:, safe_uri:)
          @api_key = api_key
          @http = http
          @safe_uri = safe_uri
        end

        def perform(verb:, endpoint:, field_mask:, params: nil, body: nil)
          uri = URI(endpoint)
          query = params&.compact
          uri.query = URI.encode_www_form(query) if query&.any?
          call = PlacesRequest.new(verb: verb, uri: uri, field_mask: field_mask, body: body)
          parse(dispatch(call), uri)
        end

        private

        def dispatch(call)
          return @http.call(call) if @http

          start_ssl(call.uri) { |http| http.request(net_request(call)) }
        rescue SocketError, Timeout::Error, Errno::ECONNREFUSED, Errno::ECONNRESET, OpenSSL::SSL::SSLError => e
          raise RequestError, "Geocoding request failed (#{e.class})"
        end

        def start_ssl(uri, &)
          Net::HTTP.start(
            uri.host,
            uri.port,
            use_ssl: true,
            open_timeout: Http::OPEN_TIMEOUT,
            read_timeout: Http::READ_TIMEOUT,
            &
          )
        end

        def net_request(call)
          request_class = call.verb == :post ? Net::HTTP::Post : Net::HTTP::Get
          net = request_class.new(call.uri.request_uri)
          net["X-Goog-Api-Key"] = @api_key
          net["X-Goog-FieldMask"] = call.field_mask
          attach_json_body(net, call.body)
          net
        end

        def attach_json_body(net, body)
          return if body.nil?

          net["Content-Type"] = "application/json"
          net.body = body
        end

        def parse(response, uri)
          code = response_code(response)
          payload = code == "404" ? nil : json_body(response, uri)
          return place_not_found(uri) if code == "404" || not_found_payload?(payload)
          return payload if code.start_with?("2") && !places_error?(payload)

          raise RequestError, failure_message(code, payload, uri)
        end

        def not_found_payload?(payload)
          places_error?(payload) && payload.dig("error", "status").to_s == "NOT_FOUND"
        end

        def places_error?(payload)
          payload.is_a?(Hash) && payload["error"].is_a?(Hash)
        end

        def place_not_found(uri)
          raise NotFound, "No place result for #{@safe_uri.call(uri)}"
        end

        def failure_message(code, payload, uri)
          status = payload.is_a?(Hash) ? payload.dig("error", "status").to_s : ""
          detail = status.empty? ? "HTTP #{code}" : status
          "Places #{detail} for #{@safe_uri.call(uri)}"
        end

        def json_body(response, uri)
          JSON.parse(response.body.to_s)
        rescue JSON::ParserError
          raise RequestError, "Places returned invalid JSON for #{@safe_uri.call(uri)}"
        end

        def response_code(response)
          response.respond_to?(:code) ? response.code.to_s : "unknown"
        end
      end

      class Http
        OPEN_TIMEOUT = 5
        READ_TIMEOUT = 10

        def initialize(api_key:, http: nil)
          @api_key = api_key
          @http = http
        end

        def get(endpoint, params)
          uri = request_uri(endpoint, params)
          response = perform_request(uri)
          parse_json(response, uri)
        end

        def post_json(endpoint, body, field_mask:)
          places.perform(verb: :post, endpoint: endpoint, field_mask: field_mask, body: JSON.generate(body))
        end

        def get_place(endpoint, params, field_mask:)
          places.perform(verb: :get, endpoint: endpoint, params: params, field_mask: field_mask)
        end

        def ok_payload?(payload)
          payload["status"].to_s == "OK"
        end

        def zero_results?(payload)
          %w[ZERO_RESULTS NOT_FOUND].include?(payload["status"].to_s)
        end

        def assert_ok!(payload, uri)
          return if ok_payload?(payload)
          raise NotFound, "No geocoding result for #{safe_uri(uri)}" if zero_results?(payload)

          raise RequestError, "Geocoding #{payload['status']} for #{safe_uri(uri)}"
        end

        def request_uri(endpoint, params)
          uri = URI(endpoint)
          uri.query = URI.encode_www_form(params.merge(key: @api_key))
          uri
        end

        def safe_uri(uri)
          filtered = uri.dup
          params = URI.decode_www_form(filtered.query.to_s).to_h.except("key")
          filtered.query = params.empty? ? nil : URI.encode_www_form(params)
          filtered.to_s
        end

        private

        def places
          @places ||= PlacesExchange.new(api_key: @api_key, http: @http, safe_uri: method(:safe_uri))
        end

        def perform_request(uri)
          return @http.call(uri) if @http

          start_ssl_get(uri)
        rescue SocketError, Timeout::Error, Errno::ECONNREFUSED, Errno::ECONNRESET, OpenSSL::SSL::SSLError => e
          raise RequestError, "Geocoding request failed (#{e.class})"
        end

        def start_ssl_get(uri)
          start_ssl(uri) { |http| http.request(Net::HTTP::Get.new(uri.request_uri)) }
        end

        def start_ssl(uri, &)
          Net::HTTP.start(
            uri.host,
            uri.port,
            use_ssl: true,
            open_timeout: OPEN_TIMEOUT,
            read_timeout: READ_TIMEOUT,
            &
          )
        end

        def parse_json(response, uri)
          unless response.respond_to?(:code) && response.code.to_s.start_with?("2")
            raise RequestError, "Geocoding HTTP #{response_code(response)} for #{safe_uri(uri)}"
          end

          JSON.parse(response.body.to_s)
        rescue JSON::ParserError
          raise RequestError, "Geocoding returned invalid JSON for #{safe_uri(uri)}"
        end

        def response_code(response)
          response.respond_to?(:code) ? response.code : "unknown"
        end
      end
    end
  end
end

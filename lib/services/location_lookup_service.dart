import 'api_client.dart';
import 'api_config.dart';

class LocationSuggestionItem {
  final String placeId;
  final String name;
  final String? secondaryText;
  final String description;
  final List<String> types;

  const LocationSuggestionItem({
    required this.placeId,
    required this.name,
    this.secondaryText,
    required this.description,
    this.types = const [],
  });

  factory LocationSuggestionItem.fromJson(Map<String, dynamic> json) {
    final nameStr = (json['name'] ?? json['description'] ?? '').toString().trim();
    final descStr = (json['description'] ?? nameStr).toString().trim();
    final secRaw = json['secondary_text']?.toString().trim();
    final typesList = (json['types'] is List)
        ? (json['types'] as List).map((e) => e.toString()).toList()
        : const <String>[];

    return LocationSuggestionItem(
      placeId: (json['place_id'] ?? '').toString().trim(),
      name: nameStr,
      secondaryText: (secRaw != null && secRaw.isNotEmpty) ? secRaw : null,
      description: descStr.isNotEmpty ? descStr : nameStr,
      types: typesList,
    );
  }
}

class LocationPlaceDetails {
  final String placeId;
  final String name;
  final String formattedAddress;
  final String country;
  final String countryCode;
  final String region;
  final String city;
  final String area;
  final String pincode;

  const LocationPlaceDetails({
    this.placeId = '',
    this.name = '',
    this.formattedAddress = '',
    this.country = '',
    this.countryCode = '',
    this.region = '',
    this.city = '',
    this.area = '',
    this.pincode = '',
  });

  factory LocationPlaceDetails.fromJson(Map<String, dynamic> json) {
    return LocationPlaceDetails(
      placeId: (json['place_id'] ?? '').toString().trim(),
      name: (json['name'] ?? '').toString().trim(),
      formattedAddress: (json['formatted_address'] ?? '').toString().trim(),
      country: (json['country'] ?? '').toString().trim(),
      countryCode: (json['country_code'] ?? '').toString().trim().toUpperCase(),
      region: (json['region'] ?? '').toString().trim(),
      city: (json['city'] ?? '').toString().trim(),
      area: (json['area'] ?? '').toString().trim(),
      pincode: (json['pincode'] ?? '').toString().trim(),
    );
  }
}

/// Service wrapping the backend `/meta/locations/*` endpoints (public GET, no Bearer token).
class LocationLookupService {
  static Future<dynamic> _getWithVersionFallback(
    String v1Url, {
    Map<String, dynamic>? queryParams,
  }) async {
    try {
      return await ApiClient.get(
        v1Url,
        queryParams: queryParams,
        token: '',
        retryOn401: false,
      );
    } on ApiException catch (e) {
      if (e.statusCode == 404 && v1Url.contains('/api/v1/')) {
        final fallbackUrl = v1Url.replaceFirst('/api/v1/', '/api/');
        return await ApiClient.get(
          fallbackUrl,
          queryParams: queryParams,
          token: '',
          retryOn401: false,
        );
      }
      rethrow;
    }
  }

  static List<LocationSuggestionItem> _parseItems(dynamic response) {
    if (response is Map<String, dynamic>) {
      final data = response['data'] is Map<String, dynamic>
          ? response['data'] as Map<String, dynamic>
          : response;
      final rawItems = data['items'] is List
          ? data['items'] as List
          : (response['items'] is List ? response['items'] as List : const []);
      return rawItems
          .whereType<Map>()
          .map((m) => LocationSuggestionItem.fromJson(Map<String, dynamic>.from(m)))
          .where((item) => item.name.isNotEmpty || item.description.isNotEmpty)
          .toList();
    }
    return const [];
  }

  static LocationPlaceDetails? _parseLocation(dynamic response) {
    if (response is Map<String, dynamic>) {
      final data = response['data'] is Map<String, dynamic>
          ? response['data'] as Map<String, dynamic>
          : response;
      final loc = data['location'] is Map<String, dynamic>
          ? data['location'] as Map<String, dynamic>
          : (data['location'] is Map
              ? Map<String, dynamic>.from(data['location'] as Map)
              : null);
      if (loc != null) {
        return LocationPlaceDetails.fromJson(loc);
      }
    }
    return null;
  }

  /// 1. Search Country: GET /meta/locations/countries?q=...
  static Future<List<LocationSuggestionItem>> searchCountries(String query) async {
    try {
      final res = await _getWithVersionFallback(
        ApiConfig.metaLocationCountries,
        queryParams: {
          if (query.trim().isNotEmpty) 'q': query.trim(),
        },
      );
      return _parseItems(res);
    } catch (_) {
      return const [];
    }
  }

  /// 2. Search State / Region: GET /meta/locations/regions?q=...&country=...&country_code=...
  static Future<List<LocationSuggestionItem>> searchRegions({
    required String query,
    String? country,
    String? countryCode,
  }) async {
    try {
      final res = await _getWithVersionFallback(
        ApiConfig.metaLocationRegions,
        queryParams: {
          if (query.trim().isNotEmpty) 'q': query.trim(),
          if (country != null && country.trim().isNotEmpty)
            'country': country.trim(),
          if (countryCode != null && countryCode.trim().isNotEmpty)
            'country_code': countryCode.trim(),
        },
      );
      return _parseItems(res);
    } catch (_) {
      return const [];
    }
  }

  /// 3. Search City: GET /meta/locations/cities?q=...&region=...&country=...&country_code=...
  static Future<List<LocationSuggestionItem>> searchCities({
    required String query,
    String? region,
    String? country,
    String? countryCode,
  }) async {
    try {
      final res = await _getWithVersionFallback(
        ApiConfig.metaLocationCities,
        queryParams: {
          if (query.trim().isNotEmpty) 'q': query.trim(),
          if (region != null && region.trim().isNotEmpty)
            'region': region.trim(),
          if (country != null && country.trim().isNotEmpty)
            'country': country.trim(),
          if (countryCode != null && countryCode.trim().isNotEmpty)
            'country_code': countryCode.trim(),
        },
      );
      return _parseItems(res);
    } catch (_) {
      return const [];
    }
  }

  /// 4. Search Area: GET /meta/locations/areas?q=...&city=...&region=...&country=...&country_code=...
  static Future<List<LocationSuggestionItem>> searchAreas({
    required String query,
    String? city,
    String? region,
    String? country,
    String? countryCode,
  }) async {
    try {
      final res = await _getWithVersionFallback(
        ApiConfig.metaLocationAreas,
        queryParams: {
          if (query.trim().isNotEmpty) 'q': query.trim(),
          if (city != null && city.trim().isNotEmpty) 'city': city.trim(),
          if (region != null && region.trim().isNotEmpty)
            'region': region.trim(),
          if (country != null && country.trim().isNotEmpty)
            'country': country.trim(),
          if (countryCode != null && countryCode.trim().isNotEmpty)
            'country_code': countryCode.trim(),
        },
      );
      return _parseItems(res);
    } catch (_) {
      return const [];
    }
  }

  /// 4b. Search Address / Area (for Non On Site supporting evidence):
  /// GET /meta/locations/addresses?q=...&country_code=...
  /// Optional params: city, region, country
  static Future<List<LocationSuggestionItem>> searchAddresses({
    required String query,
    String? countryCode,
    String? city,
    String? region,
    String? country,
  }) async {
    try {
      final res = await _getWithVersionFallback(
        ApiConfig.metaLocationAddresses,
        queryParams: {
          if (query.trim().isNotEmpty) 'q': query.trim(),
          if (countryCode != null && countryCode.trim().isNotEmpty)
            'country_code': countryCode.trim().toUpperCase(),
          if (city != null && city.trim().isNotEmpty) 'city': city.trim(),
          if (region != null && region.trim().isNotEmpty)
            'region': region.trim(),
          if (country != null && country.trim().isNotEmpty)
            'country': country.trim(),
        },
      );
      return _parseItems(res);
    } catch (_) {
      return const [];
    }
  }

  /// 5. Get Selected Place Details & Pincode: GET /meta/locations/details?place_id=...
  static Future<LocationPlaceDetails?> getPlaceDetails(String placeId) async {
    if (placeId.trim().isEmpty) return null;
    try {
      final res = await _getWithVersionFallback(
        ApiConfig.metaLocationDetails,
        queryParams: {'place_id': placeId.trim()},
      );
      return _parseLocation(res);
    } catch (_) {
      return null;
    }
  }

  /// Fallback Lookup by Area Text: GET /meta/locations/pincode?area=...&city=...&region=...&country=...&country_code=...
  static Future<LocationPlaceDetails?> lookupByArea({
    required String area,
    String? city,
    String? region,
    String? country,
    String? countryCode,
  }) async {
    if (area.trim().isEmpty) return null;
    try {
      final res = await _getWithVersionFallback(
        ApiConfig.metaLocationPincode,
        queryParams: {
          'area': area.trim(),
          if (city != null && city.trim().isNotEmpty) 'city': city.trim(),
          if (region != null && region.trim().isNotEmpty)
            'region': region.trim(),
          if (country != null && country.trim().isNotEmpty)
            'country': country.trim(),
          if (countryCode != null && countryCode.trim().isNotEmpty)
            'country_code': countryCode.trim(),
        },
      );
      return _parseLocation(res);
    } catch (_) {
      return null;
    }
  }
}

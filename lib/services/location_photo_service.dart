import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

class LocationCoordinates {
  final double latitude;
  final double longitude;
  final double? accuracy;

  const LocationCoordinates({
    required this.latitude,
    required this.longitude,
    this.accuracy,
  });
}

class ReverseGeocodedLocation {
  final String headline; // e.g. "Hyderabad, Telangana, India"
  final String fullAddress;
  final String countryCode; // e.g. "IN"
  final String flagEmoji; // e.g. "🇮🇳"

  const ReverseGeocodedLocation({
    required this.headline,
    required this.fullAddress,
    required this.countryCode,
    required this.flagEmoji,
  });
}

class GeocodedPlaceInfo {
  final double latitude;
  final double longitude;
  final String formattedAddress;
  final String area;
  final String country;
  final String countryCode;
  final String state;
  final String city;
  final String pincode;

  const GeocodedPlaceInfo({
    required this.latitude,
    required this.longitude,
    required this.formattedAddress,
    this.area = '',
    required this.country,
    required this.countryCode,
    required this.state,
    required this.city,
    required this.pincode,
  });

  GeocodedPlaceInfo copyWith({
    double? latitude,
    double? longitude,
    String? formattedAddress,
    String? area,
    String? country,
    String? countryCode,
    String? state,
    String? city,
    String? pincode,
  }) {
    return GeocodedPlaceInfo(
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      formattedAddress: formattedAddress ?? this.formattedAddress,
      area: area ?? this.area,
      country: country ?? this.country,
      countryCode: countryCode ?? this.countryCode,
      state: state ?? this.state,
      city: city ?? this.city,
      pincode: pincode ?? this.pincode,
    );
  }
}

class PlaceSuggestion {
  final String placeId;
  final String description;
  final String mainText;
  final String secondaryText;
  final double? latitude;
  final double? longitude;
  final GeocodedPlaceInfo? resolvedPlace;

  const PlaceSuggestion({
    required this.placeId,
    required this.description,
    required this.mainText,
    required this.secondaryText,
    this.latitude,
    this.longitude,
    this.resolvedPlace,
  });
}

class StampedPhotoResult {
  final String filePath;
  final String fileName;
  final double latitude;
  final double longitude;
  final String headline;
  final String fullAddress;
  final String capturedAt;

  const StampedPhotoResult({
    required this.filePath,
    required this.fileName,
    required this.latitude,
    required this.longitude,
    required this.headline,
    required this.fullAddress,
    required this.capturedAt,
  });
}

class LocationFetchException implements Exception {
  final String code;
  final String message;

  const LocationFetchException(this.code, this.message);

  @override
  String toString() => message;
}

class LocationPhotoService {
  /// Google API Key provided by user for Maps Static & Geocoding APIs
  static const String googleApiKey =
      'AIzaSyCKZtJ465HeP2cUc7H4EeAxrLBeGc_szmo';

  static const MethodChannel _locationChannel =
      MethodChannel('com.azista.idf/location');

  /// Fetches the current device GPS coordinates via native Android/iOS channel.
  static Future<LocationCoordinates> getCurrentLocation() async {
    try {
      final result =
          await _locationChannel.invokeMethod<dynamic>('getCurrentLocation');
      if (result is Map) {
        final lat = (result['latitude'] as num?)?.toDouble();
        final lng = (result['longitude'] as num?)?.toDouble();
        final acc = (result['accuracy'] as num?)?.toDouble();
        if (lat != null && lng != null) {
          return LocationCoordinates(
            latitude: lat,
            longitude: lng,
            accuracy: acc,
          );
        }
      }
      throw const LocationFetchException(
        'LOCATION_UNAVAILABLE',
        'Could not read device GPS coordinates.',
      );
    } on PlatformException catch (e) {
      throw LocationFetchException(
        e.code,
        e.message ?? 'Could not fetch current location.',
      );
    }
  }

  /// Converts a 2-letter ISO country code (e.g. "IN") to its flag emoji ("🇮🇳").
  static String countryCodeToFlag(String? code) {
    if (code == null) return '';
    final clean = code.trim().toUpperCase();
    if (clean.length != 2) return '';
    final first = clean.codeUnitAt(0);
    final second = clean.codeUnitAt(1);
    if (first < 65 || first > 90 || second < 65 || second > 90) return '';
    return String.fromCharCode(0x1F1E6 + (first - 65)) +
        String.fromCharCode(0x1F1E6 + (second - 65));
  }

  /// Parses a Google Geocoding API `results` list into a structured [GeocodedPlaceInfo].
  static GeocodedPlaceInfo? _parseGoogleGeocodeResults(
    List<dynamic> rawResults, {
    double? fallbackLat,
    double? fallbackLng,
  }) {
    final results = rawResults.whereType<Map>().toList();
    if (results.isEmpty) return null;

    double? lat = fallbackLat;
    double? lng = fallbackLng;
    String fullAddress = '';
    String city = '';
    String state = '';
    String country = '';
    String countryCode = '';
    String pincode = '';

    String streetNumber = '';
    String route = '';
    String sublocality2 = '';
    String sublocality1 = '';
    String neighborhood = '';

    for (final r in results) {
      final types = (r['types'] is List)
          ? (r['types'] as List).map((e) => e.toString()).toList()
          : <String>[];
      final formatted = r['formatted_address']?.toString().trim() ?? '';
      if (fullAddress.isEmpty &&
          formatted.isNotEmpty &&
          !types.contains('plus_code')) {
        fullAddress = formatted;
      }

      if ((lat == null || lng == null) && r['geometry'] is Map) {
        final loc = (r['geometry'] as Map)['location'];
        if (loc is Map) {
          lat ??= (loc['lat'] as num?)?.toDouble();
          lng ??= (loc['lng'] as num?)?.toDouble();
        }
      }

      if (r['address_components'] is List) {
        for (final comp in (r['address_components'] as List)) {
          if (comp is! Map) continue;
          final cTypes = (comp['types'] is List)
              ? (comp['types'] as List).map((e) => e.toString()).toList()
              : <String>[];
          final longName = comp['long_name']?.toString().trim() ?? '';
          final shortName = comp['short_name']?.toString().trim() ?? '';

          if (streetNumber.isEmpty && cTypes.contains('street_number')) {
            streetNumber = longName;
          }
          if (route.isEmpty && cTypes.contains('route')) {
            route = longName;
          }
          if (neighborhood.isEmpty && cTypes.contains('neighborhood')) {
            neighborhood = longName;
          }
          if (sublocality2.isEmpty &&
              cTypes.contains('sublocality_level_2')) {
            sublocality2 = longName;
          }
          if (sublocality1.isEmpty &&
              (cTypes.contains('sublocality_level_1') ||
                  cTypes.contains('sublocality'))) {
            sublocality1 = longName;
          }
          if (city.isEmpty &&
              (cTypes.contains('locality') ||
                  cTypes.contains('administrative_area_level_2'))) {
            city = longName;
          }
          if (state.isEmpty &&
              cTypes.contains('administrative_area_level_1')) {
            state = longName;
          }
          if (country.isEmpty && cTypes.contains('country')) {
            country = longName;
            countryCode = shortName;
          }
          if (pincode.isEmpty && cTypes.contains('postal_code')) {
            pincode = longName;
          }
        }
      }
    }

    if (fullAddress.isEmpty) {
      fullAddress = results.first['formatted_address']?.toString().trim() ?? '';
    }

    if (lat == null || lng == null) return null;

    final roadLine = [streetNumber, route].where((s) => s.isNotEmpty).join(' ');
    final areaParts = <String>[
      if (roadLine.isNotEmpty) roadLine,
      if (neighborhood.isNotEmpty) neighborhood,
      if (sublocality2.isNotEmpty) sublocality2,
      if (sublocality1.isNotEmpty) sublocality1,
    ];
    final dedupArea = <String>[];
    for (final p in areaParts) {
      if (!dedupArea.any((e) => e.toLowerCase() == p.toLowerCase())) {
        dedupArea.add(p);
      }
    }

    return GeocodedPlaceInfo(
      latitude: lat,
      longitude: lng,
      formattedAddress: fullAddress,
      area: dedupArea.join(', '),
      country: country,
      countryCode: countryCode,
      state: state,
      city: city,
      pincode: pincode,
    );
  }

  /// Parses an OpenStreetMap Nominatim response map into [GeocodedPlaceInfo].
  static GeocodedPlaceInfo? _parseNominatimItem(
    Map<dynamic, dynamic> data, {
    double? fallbackLat,
    double? fallbackLng,
  }) {
    final lat = double.tryParse(data['lat']?.toString() ?? '') ?? fallbackLat;
    final lng = double.tryParse(data['lon']?.toString() ?? '') ?? fallbackLng;
    if (lat == null || lng == null) return null;

    final addr = data['address'] is Map ? data['address'] as Map : {};
    final house = (addr['house_number'] ?? '').toString().trim();
    final road = (addr['road'] ?? addr['pedestrian'] ?? '').toString().trim();
    final neighbourhood = (addr['neighbourhood'] ??
            addr['quarter'] ??
            addr['residential'] ??
            addr['hamlet'] ??
            '')
        .toString()
        .trim();
    final suburb = (addr['suburb'] ??
            addr['city_district'] ??
            addr['locality'] ??
            '')
        .toString()
        .trim();
    final city = (addr['city'] ??
            addr['town'] ??
            addr['village'] ??
            addr['county'] ??
            addr['state_district'] ??
            suburb)
        .toString()
        .trim();
    final state = (addr['state'] ?? '').toString().trim();
    final country = (addr['country'] ?? '').toString().trim();
    final countryCode =
        (addr['country_code'] ?? '').toString().trim().toUpperCase();
    final pincode = (addr['postcode'] ?? '').toString().trim();
    final fullAddress = (data['display_name'] ?? '').toString().trim();

    final roadLine = [house, road].where((s) => s.isNotEmpty).join(' ');
    final areaParts = <String>[
      if (roadLine.isNotEmpty) roadLine,
      if (neighbourhood.isNotEmpty) neighbourhood,
      if (suburb.isNotEmpty && suburb.toLowerCase() != city.toLowerCase())
        suburb,
    ];
    final dedupArea = <String>[];
    for (final p in areaParts) {
      if (!dedupArea.any((e) => e.toLowerCase() == p.toLowerCase())) {
        dedupArea.add(p);
      }
    }

    return GeocodedPlaceInfo(
      latitude: lat,
      longitude: lng,
      formattedAddress: fullAddress,
      area: dedupArea.join(', '),
      country: country,
      countryCode: countryCode,
      state: state,
      city: city,
      pincode: pincode,
    );
  }

  static bool _containsArabicOrNonLatinScript(String text) {
    return RegExp(
      r'[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF\u0E00-\u0E7F\u4E00-\u9FFF]',
    ).hasMatch(text);
  }

  /// Reverse-geocodes coordinates into full place details including pincode.
  static Future<GeocodedPlaceInfo?> reverseGeocodePlace(
    double lat,
    double lng,
  ) async {
    GeocodedPlaceInfo? googlePlace;
    try {
      final uri = Uri.parse(
        'https://maps.googleapis.com/maps/api/geocode/json'
        '?latlng=$lat,$lng&language=en&key=$googleApiKey',
      );
      final res = await http.get(uri).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final jsonMap = jsonDecode(res.body);
        if (jsonMap is Map &&
            jsonMap['status'] == 'OK' &&
            jsonMap['results'] is List) {
          googlePlace = _parseGoogleGeocodeResults(
            jsonMap['results'] as List,
            fallbackLat: lat,
            fallbackLng: lng,
          );
          if (googlePlace != null && googlePlace.pincode.isNotEmpty) {
            return googlePlace;
          }
        }
      }
    } catch (e) {
      debugPrint('⚠️ Google reverseGeocodePlace fallback notice: $e');
    }

    // Fallback or supplement pincode/area via OpenStreetMap Nominatim (English)
    GeocodedPlaceInfo? resolvedPlace = googlePlace;
    try {
      final uri = Uri.parse(
        'https://nominatim.openstreetmap.org/reverse'
        '?format=jsonv2&lat=$lat&lon=$lng&zoom=18&addressdetails=1&accept-language=en',
      );
      final res = await http.get(
        uri,
        headers: {
          'User-Agent': 'IDFActivateApp/1.0',
          'Accept-Language': 'en',
        },
      ).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        if (data is Map) {
          final nom = _parseNominatimItem(
            data,
            fallbackLat: lat,
            fallbackLng: lng,
          );
          if (resolvedPlace != null && nom != null) {
            resolvedPlace = resolvedPlace.copyWith(
              pincode: resolvedPlace.pincode.isNotEmpty
                  ? resolvedPlace.pincode
                  : nom.pincode,
              area: resolvedPlace.area.isNotEmpty
                  ? resolvedPlace.area
                  : nom.area,
              city:
                  resolvedPlace.city.isNotEmpty ? resolvedPlace.city : nom.city,
              state: resolvedPlace.state.isNotEmpty
                  ? resolvedPlace.state
                  : nom.state,
              country: resolvedPlace.country.isNotEmpty
                  ? resolvedPlace.country
                  : nom.country,
              countryCode: resolvedPlace.countryCode.isNotEmpty
                  ? resolvedPlace.countryCode
                  : nom.countryCode,
            );
          } else if (nom != null) {
            resolvedPlace = nom;
          }
        }
      }
    } catch (e) {
      debugPrint('⚠️ Nominatim reverseGeocodePlace notice: $e');
    }

    // Supplement missing pincode/area via Photon reverse if Nominatim omitted postcode
    if (resolvedPlace == null ||
        resolvedPlace.pincode.isEmpty ||
        resolvedPlace.area.isEmpty) {
      try {
        final uri = Uri.parse(
          'https://photon.komoot.io/reverse?lat=$lat&lon=$lng&lang=en&limit=3',
        );
        final res = await http.get(
          uri,
          headers: {
            'User-Agent': 'IDFActivateApp/1.0',
            'Accept-Language': 'en',
          },
        ).timeout(const Duration(seconds: 7));
        if (res.statusCode == 200) {
          final jsonMap = jsonDecode(res.body);
          if (jsonMap is Map && jsonMap['features'] is List) {
            for (final f in (jsonMap['features'] as List)) {
              if (f is! Map || f['properties'] is! Map) continue;
              final props = f['properties'] as Map;
              final pPin = props['postcode']?.toString().trim() ?? '';
              final pName = props['name']?.toString().trim() ?? '';
              final pStreet = props['street']?.toString().trim() ?? '';
              final pLoc = props['locality']?.toString().trim() ?? '';
              final pDist = props['district']?.toString().trim() ?? '';
              final pCity = props['city']?.toString().trim() ?? '';
              final pState = props['state']?.toString().trim() ?? '';
              final pCountry = props['country']?.toString().trim() ?? '';
              final pCode =
                  props['countrycode']?.toString().trim().toUpperCase() ?? '';

              final areaParts = [
                if (pStreet.isNotEmpty) pStreet,
                if (pName.isNotEmpty && pName != pStreet) pName,
                if (pLoc.isNotEmpty && pLoc != pName) pLoc,
                if (pDist.isNotEmpty && pDist != pLoc && pDist != pCity) pDist,
              ].where((s) => !_containsArabicOrNonLatinScript(s)).toList();
              final pArea = areaParts.join(', ');

              if (resolvedPlace == null) {
                resolvedPlace = GeocodedPlaceInfo(
                  latitude: lat,
                  longitude: lng,
                  formattedAddress: [pArea, pCity, pState, pPin, pCountry]
                      .where((s) => s.isNotEmpty)
                      .join(', '),
                  area: pArea,
                  country: pCountry,
                  countryCode: pCode,
                  state: pState,
                  city: pCity.isNotEmpty ? pCity : pDist,
                  pincode: pPin,
                );
              } else {
                resolvedPlace = resolvedPlace.copyWith(
                  pincode: resolvedPlace.pincode.isNotEmpty
                      ? resolvedPlace.pincode
                      : pPin,
                  area: resolvedPlace.area.isNotEmpty
                      ? resolvedPlace.area
                      : pArea,
                  city: resolvedPlace.city.isNotEmpty
                      ? resolvedPlace.city
                      : pCity,
                  state: resolvedPlace.state.isNotEmpty
                      ? resolvedPlace.state
                      : pState,
                  country: resolvedPlace.country.isNotEmpty
                      ? resolvedPlace.country
                      : pCountry,
                  countryCode: resolvedPlace.countryCode.isNotEmpty
                      ? resolvedPlace.countryCode
                      : pCode,
                );
              }
              if (resolvedPlace.pincode.isNotEmpty) break;
            }
          }
        }
      } catch (e) {
        debugPrint('⚠️ Photon reverse notice: $e');
      }
    }

    // Final area-based pincode fallback via Nominatim search if postcode was still missing
    final basePlace = resolvedPlace;
    if (basePlace != null &&
        basePlace.pincode.isEmpty &&
        (basePlace.area.isNotEmpty || basePlace.city.isNotEmpty)) {
      try {
        final q = [
          if (basePlace.area.isNotEmpty) basePlace.area,
          if (basePlace.city.isNotEmpty) basePlace.city,
          if (basePlace.state.isNotEmpty) basePlace.state,
          if (basePlace.country.isNotEmpty) basePlace.country,
        ].join(', ');
        final uri = Uri.parse(
          'https://nominatim.openstreetmap.org/search'
          '?format=jsonv2&addressdetails=1&accept-language=en&limit=3&q=${Uri.encodeComponent(q)}',
        );
        final res = await http.get(
          uri,
          headers: {
            'User-Agent': 'IDFActivateApp/1.0',
            'Accept-Language': 'en',
          },
        ).timeout(const Duration(seconds: 6));
        if (res.statusCode == 200) {
          final list = jsonDecode(res.body);
          if (list is List) {
            for (final item in list) {
              if (item is! Map) continue;
              final parsed = _parseNominatimItem(item);
              if (parsed != null && parsed.pincode.isNotEmpty) {
                resolvedPlace = basePlace.copyWith(pincode: parsed.pincode);
                break;
              }
            }
          }
        }
      } catch (_) {}
    }

    return resolvedPlace;
  }

  /// Forward-geocodes entered location fields (Address, City, Region/State, Country)
  /// to resolve coordinates, formatted address, and pincode/postal code.
  static Future<GeocodedPlaceInfo?> geocodeFromAddressFields({
    String? address,
    String? city,
    String? state,
    String? country,
  }) async {
    final parts = [
      if (address != null && address.trim().isNotEmpty) address.trim(),
      if (city != null && city.trim().isNotEmpty) city.trim(),
      if (state != null && state.trim().isNotEmpty) state.trim(),
      if (country != null && country.trim().isNotEmpty) country.trim(),
    ];
    if (parts.isEmpty) return null;
    final query = parts.join(', ');

    GeocodedPlaceInfo? place;

    // 1. Try Google Geocoding API
    try {
      final uri = Uri.parse(
        'https://maps.googleapis.com/maps/api/geocode/json'
        '?address=${Uri.encodeComponent(query)}&language=en&key=$googleApiKey',
      );
      final res = await http.get(uri).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final jsonMap = jsonDecode(res.body);
        if (jsonMap is Map &&
            jsonMap['status'] == 'OK' &&
            jsonMap['results'] is List) {
          place = _parseGoogleGeocodeResults(jsonMap['results'] as List);
        }
      }
    } catch (e) {
      debugPrint('⚠️ Google forward geocode notice: $e');
    }

    // 2. Fallback to Photon (limit=5, prioritizing exact area + city/state + pincode)
    final hasArea = address != null && address.trim().isNotEmpty;
    final cityNorm = (city ?? '').trim().toLowerCase();
    final stateNorm = (state ?? '').trim().toLowerCase();
    final areaTokens = (address ?? '')
        .trim()
        .toLowerCase()
        .split(RegExp(r'[\s,]+'))
        .where((t) => t.length >= 2)
        .toList();

    int scorePlace(GeocodedPlaceInfo cand) {
      int score = 0;
      if (cand.pincode.isNotEmpty) score += 4;
      final hay =
          '${cand.area} ${cand.city} ${cand.state} ${cand.formattedAddress}'
              .toLowerCase();
      if (cityNorm.isNotEmpty && hay.contains(cityNorm)) score += 3;
      if (stateNorm.isNotEmpty && hay.contains(stateNorm)) score += 2;
      for (final tok in areaTokens) {
        if (hay.contains(tok)) score += 3;
      }
      return score;
    }

    if (place == null) {
      final photonSuggestions = (await _fetchPhotonSuggestions(query, limit: 5))
          .map((s) => s.resolvedPlace)
          .whereType<GeocodedPlaceInfo>()
          .where((p) => !_containsArabicOrNonLatinScript(p.formattedAddress))
          .toList();
      if (photonSuggestions.isNotEmpty) {
        photonSuggestions.sort((a, b) => scorePlace(b).compareTo(scorePlace(a)));
        final bestPhoton = photonSuggestions.first;
        // Only accept Photon directly if area tokens matched (when area provided) AND has pincode
        final areaMatched = !hasArea ||
            areaTokens.any((t) =>
                '${bestPhoton.area} ${bestPhoton.formattedAddress}'
                    .toLowerCase()
                    .contains(t));
        if (areaMatched && bestPhoton.pincode.isNotEmpty) {
          place = bestPhoton;
        } else if (areaMatched) {
          place = bestPhoton;
        }
      }
    }

    // 3. Fallback to OpenStreetMap Nominatim search (English, limit=5)
    if (place == null || (hasArea && place.pincode.isEmpty)) {
      try {
        final uri = Uri.parse(
          'https://nominatim.openstreetmap.org/search'
          '?format=jsonv2&addressdetails=1&accept-language=en&limit=5&q=${Uri.encodeComponent(query)}',
        );
        final res = await http.get(
          uri,
          headers: {
            'User-Agent': 'IDFActivateApp/1.0',
            'Accept-Language': 'en',
          },
        ).timeout(const Duration(seconds: 8));
        if (res.statusCode == 200) {
          final data = jsonDecode(res.body);
          if (data is List && data.isNotEmpty) {
            final nomPlaces = data
                .whereType<Map>()
                .map((m) => _parseNominatimItem(m))
                .whereType<GeocodedPlaceInfo>()
                .toList();
            if (nomPlaces.isNotEmpty) {
              nomPlaces.sort((a, b) => scorePlace(b).compareTo(scorePlace(a)));
              final bestNom = nomPlaces.first;
              if (place == null || scorePlace(bestNom) >= scorePlace(place)) {
                place = bestNom;
              }
            }
          }
        }
      } catch (e) {
        debugPrint('⚠️ Nominatim forward geocode notice: $e');
      }
    }

    // 4. If forward geocode got coordinates for area/city but lacked postal_code,
    // reverse-geocode the center coordinates at zoom=18 to prefill exact area pincode.
    if (place != null && place.pincode.isEmpty) {
      final rev = await reverseGeocodePlace(place.latitude, place.longitude);
      if (rev != null && rev.pincode.isNotEmpty) {
        place = place.copyWith(
          pincode: rev.pincode,
          area: place.area.isNotEmpty ? place.area : rev.area,
          formattedAddress: place.formattedAddress.isNotEmpty
              ? place.formattedAddress
              : rev.formattedAddress,
        );
      }
    }

    return place;
  }

  /// Reverse-geocodes coordinates using Google Geocoding API (with Nominatim fallback).
  static Future<ReverseGeocodedLocation> reverseGeocode(
    double lat,
    double lng,
  ) async {
    final place = await reverseGeocodePlace(lat, lng);
    if (place != null) {
      final headlineParts = [place.city, place.state, place.country]
          .where((s) => s.isNotEmpty)
          .toList();
      final headline = headlineParts.isNotEmpty
          ? headlineParts.join(', ')
          : (place.formattedAddress.isNotEmpty
              ? place.formattedAddress
              : 'GPS Location Verified');

      return ReverseGeocodedLocation(
        headline: headline,
        fullAddress: place.formattedAddress.isNotEmpty
            ? place.formattedAddress
            : 'Lat ${lat.toStringAsFixed(6)}, Long ${lng.toStringAsFixed(6)}',
        countryCode: place.countryCode,
        flagEmoji: countryCodeToFlag(place.countryCode),
      );
    }

    // Offline coordinates-only fallback
    return ReverseGeocodedLocation(
      headline: 'GPS Location Verified',
      fullAddress:
          'Lat ${lat.toStringAsFixed(6)}°, Long ${lng.toStringAsFixed(6)}°',
      countryCode: '',
      flagEmoji: '',
    );
  }

  static GeocodedPlaceInfo? _parseGoogleV1Place(Map<dynamic, dynamic> placeMap) {
    final loc = placeMap['location'];
    if (loc is! Map) return null;
    final lat = (loc['latitude'] as num?)?.toDouble();
    final lng = (loc['longitude'] as num?)?.toDouble();
    if (lat == null || lng == null) return null;

    final formatted = placeMap['formattedAddress']?.toString() ?? '';
    String country = '';
    String countryCode = '';
    String state = '';
    String city = '';
    String pincode = '';

    final components = placeMap['addressComponents'];
    if (components is List) {
      for (final comp in components) {
        if (comp is! Map) continue;
        final types = (comp['types'] is List)
            ? (comp['types'] as List).map((e) => e.toString()).toList()
            : <String>[];
        final longText = comp['longText']?.toString() ?? '';
        final shortText = comp['shortText']?.toString() ?? '';
        if (types.contains('postal_code') && pincode.isEmpty) {
          pincode = longText;
        } else if (types.contains('locality') && city.isEmpty) {
          city = longText;
        } else if (types.contains('administrative_area_level_2') &&
            city.isEmpty) {
          city = longText;
        } else if (types.contains('administrative_area_level_1') &&
            state.isEmpty) {
          state = longText;
        } else if (types.contains('country')) {
          country = longText;
          countryCode = shortText;
        }
      }
    }

    return GeocodedPlaceInfo(
      latitude: lat,
      longitude: lng,
      formattedAddress: formatted,
      country: country,
      countryCode: countryCode,
      state: state,
      city: city,
      pincode: pincode,
    );
  }

  static Future<List<PlaceSuggestion>> _fetchPhotonSuggestions(
    String query, {
    int limit = 8,
  }) async {
    try {
      final uri = Uri.parse(
        'https://photon.komoot.io/api/?q=${Uri.encodeComponent(query)}&lang=en&limit=$limit',
      );
      final res = await http.get(
        uri,
        headers: {
          'User-Agent': 'IDFActivateApp/1.0',
          'Accept-Language': 'en',
        },
      ).timeout(const Duration(seconds: 7));
      if (res.statusCode != 200) return [];

      final jsonMap = jsonDecode(res.body);
      if (jsonMap is! Map || jsonMap['features'] is! List) return [];

      final results = <PlaceSuggestion>[];
      final seen = <String>{};

      for (final feature in (jsonMap['features'] as List)) {
        if (feature is! Map) continue;
        final geom = feature['geometry'];
        final props = feature['properties'];
        if (geom is! Map || props is! Map) continue;

        final coords = geom['coordinates'];
        if (coords is! List || coords.length < 2) continue;
        final lng = (coords[0] as num?)?.toDouble();
        final lat = (coords[1] as num?)?.toDouble();
        if (lat == null || lng == null) continue;

        final name = props['name']?.toString().trim() ?? '';
        final house = props['housenumber']?.toString().trim() ?? '';
        final street = props['street']?.toString().trim() ?? '';
        final locality = props['locality']?.toString().trim() ?? '';
        final district = props['district']?.toString().trim() ?? '';
        final cityVal = props['city']?.toString().trim() ?? '';
        final county = props['county']?.toString().trim() ?? '';
        final state = props['state']?.toString().trim() ?? '';
        final postcode = props['postcode']?.toString().trim() ?? '';
        final country = props['country']?.toString().trim() ?? '';
        final countryCode =
            props['countrycode']?.toString().trim().toUpperCase() ?? '';

        final streetLine =
            [house, street].where((s) => s.isNotEmpty).join(' ');
        final mainText = name.isNotEmpty
            ? name
            : (streetLine.isNotEmpty
                ? streetLine
                : (cityVal.isNotEmpty
                    ? cityVal
                    : (district.isNotEmpty
                        ? district
                        : (state.isNotEmpty ? state : country))));
        if (mainText.isEmpty) continue;

        final rawSecondary = <String>[
          if (streetLine.isNotEmpty &&
              streetLine.toLowerCase() != mainText.toLowerCase())
            streetLine,
          if (locality.isNotEmpty &&
              locality.toLowerCase() != mainText.toLowerCase())
            locality,
          if (district.isNotEmpty &&
              district.toLowerCase() != mainText.toLowerCase() &&
              district.toLowerCase() != locality.toLowerCase())
            district,
          if (cityVal.isNotEmpty &&
              cityVal.toLowerCase() != mainText.toLowerCase())
            cityVal,
          if (state.isNotEmpty && state.toLowerCase() != cityVal.toLowerCase())
            state,
          if (postcode.isNotEmpty) postcode,
          if (country.isNotEmpty) country,
        ];

        final dedupSecondary = <String>[];
        for (final part in rawSecondary) {
          if (!dedupSecondary
              .any((e) => e.toLowerCase() == part.toLowerCase())) {
            dedupSecondary.add(part);
          }
        }
        final secondaryText = dedupSecondary.join(', ');
        final description = secondaryText.isNotEmpty
            ? '$mainText, $secondaryText'
            : mainText;

        final normKey = description.toLowerCase();
        if (!seen.add(normKey)) continue;

        final effectiveCity = cityVal.isNotEmpty
            ? cityVal
            : (district.isNotEmpty
                ? district
                : (locality.isNotEmpty ? locality : county));

        final areaParts = [
          if (streetLine.isNotEmpty) streetLine,
          if (name.isNotEmpty &&
              name.toLowerCase() != effectiveCity.toLowerCase() &&
              name.toLowerCase() != streetLine.toLowerCase())
            name,
          if (locality.isNotEmpty &&
              locality.toLowerCase() != name.toLowerCase() &&
              locality.toLowerCase() != effectiveCity.toLowerCase())
            locality,
          if (district.isNotEmpty &&
              district.toLowerCase() != locality.toLowerCase() &&
              district.toLowerCase() != effectiveCity.toLowerCase())
            district,
        ];

        results.add(
          PlaceSuggestion(
            placeId: props['osm_id']?.toString() ?? '',
            description: description,
            mainText: mainText,
            secondaryText: secondaryText,
            latitude: lat,
            longitude: lng,
            resolvedPlace: GeocodedPlaceInfo(
              latitude: lat,
              longitude: lng,
              formattedAddress: description,
              area: areaParts.join(', '),
              country: country,
              countryCode: countryCode,
              state: state,
              city: effectiveCity,
              pincode: postcode,
            ),
          ),
        );
      }

      return results;
    } catch (e) {
      debugPrint('⚠️ Photon autocomplete fallback notice: $e');
      return [];
    }
  }

  /// Fetches real Google Maps-style address autocomplete & POI suggestions
  /// using the configured API key (Places API New + Legacy Autocomplete/Text Search),
  /// with Photon fuzzy landmark search and OpenStreetMap Nominatim fallbacks.
  static Future<List<PlaceSuggestion>> fetchAddressSuggestions(
    String query,
  ) async {
    final trimmed = query.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (trimmed.length < 2) return [];

    // 1. Google Places API (New) Autocomplete
    try {
      final uri = Uri.parse(
        'https://places.googleapis.com/v1/places:autocomplete',
      );
      final res = await http
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'X-Goog-Api-Key': googleApiKey,
            },
            body: jsonEncode({'input': trimmed, 'languageCode': 'en'}),
          )
          .timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        final jsonMap = jsonDecode(res.body);
        if (jsonMap is Map && jsonMap['suggestions'] is List) {
          final list = <PlaceSuggestion>[];
          for (final s in (jsonMap['suggestions'] as List)) {
            if (s is! Map) continue;
            final pred = s['placePrediction'];
            if (pred is! Map) continue;
            final placeId = pred['placeId']?.toString() ?? '';
            final textObj = pred['text'];
            final desc =
                textObj is Map ? (textObj['text']?.toString() ?? '') : '';
            final fmt = pred['structuredFormat'] is Map
                ? pred['structuredFormat'] as Map
                : {};
            final mainObj = fmt['mainText'];
            final secObj = fmt['secondaryText'];
            final mainText =
                mainObj is Map ? (mainObj['text']?.toString() ?? desc) : desc;
            final secText =
                secObj is Map ? (secObj['text']?.toString() ?? '') : '';
            if (desc.isNotEmpty) {
              list.add(PlaceSuggestion(
                placeId: placeId,
                description: desc,
                mainText: mainText,
                secondaryText: secText,
              ));
            }
          }
          if (list.isNotEmpty) {
            debugPrint('📍 [AddressSearch][Google v1 Autocomplete] "$trimmed" -> ${list.length} results: ${list.map((e) => e.description).toList()}');
            return list;
          }
        }
      } else {
        debugPrint('⚠️ Google Places v1 Autocomplete (${res.statusCode}): ${res.body}');
      }
    } catch (e) {
      debugPrint('⚠️ Google Places v1 Autocomplete notice: $e');
    }

    // 2. Google Places API (New) Text Search (handles landmarks/checkposts/POIs)
    try {
      final uri = Uri.parse(
        'https://places.googleapis.com/v1/places:searchText',
      );
      final res = await http
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'X-Goog-Api-Key': googleApiKey,
              'X-Goog-FieldMask':
                  'places.id,places.displayName,places.formattedAddress,places.location,places.addressComponents',
            },
            body: jsonEncode({
              'textQuery': trimmed,
              'languageCode': 'en',
              'pageSize': 10,
            }),
          )
          .timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        final jsonMap = jsonDecode(res.body);
        if (jsonMap is Map && jsonMap['places'] is List) {
          final list = <PlaceSuggestion>[];
          for (final p in (jsonMap['places'] as List)) {
            if (p is! Map) continue;
            final parsed = _parseGoogleV1Place(p);
            final displayObj = p['displayName'];
            final mainText = displayObj is Map
                ? (displayObj['text']?.toString() ?? '')
                : '';
            final formatted = p['formattedAddress']?.toString() ?? '';
            final desc = formatted.isNotEmpty ? formatted : mainText;
            if (desc.isEmpty) continue;
            list.add(PlaceSuggestion(
              placeId: p['id']?.toString() ?? '',
              description: desc,
              mainText: mainText.isNotEmpty ? mainText : desc.split(',').first.trim(),
              secondaryText: formatted,
              latitude: parsed?.latitude,
              longitude: parsed?.longitude,
              resolvedPlace: parsed,
            ));
          }
          if (list.isNotEmpty) {
            debugPrint('📍 [AddressSearch][Google Legacy] "$trimmed" -> ${list.length} results: ${list.map((e) => e.description).toList()}');
            return list;
          }
        } else if (jsonMap is Map) {
          debugPrint('⚠️ Google Legacy Autocomplete status=${jsonMap['status']}: ${jsonMap['error_message']}');
        }
      }
    } catch (e) {
      debugPrint('⚠️ Google Places v1 Text Search notice: $e');
    }

    // 3. Google Places Autocomplete (Legacy Web Service)
    try {
      final uri = Uri.parse(
        'https://maps.googleapis.com/maps/api/place/autocomplete/json'
        '?input=${Uri.encodeComponent(trimmed)}&language=en&key=$googleApiKey',
      );
      final res = await http.get(uri).timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        final jsonMap = jsonDecode(res.body);
        if (jsonMap is Map &&
            jsonMap['status'] == 'OK' &&
            jsonMap['predictions'] is List) {
          final preds = (jsonMap['predictions'] as List).whereType<Map>();
          final list = preds.map((p) {
            final fmt = p['structured_formatting'] is Map
                ? p['structured_formatting'] as Map
                : {};
            final desc = p['description']?.toString() ?? '';
            return PlaceSuggestion(
              placeId: p['place_id']?.toString() ?? '',
              description: desc,
              mainText: fmt['main_text']?.toString() ?? desc,
              secondaryText: fmt['secondary_text']?.toString() ?? '',
            );
          }).where((s) => s.description.isNotEmpty).toList();
          if (list.isNotEmpty) {
            debugPrint('📍 [AddressSearch][Google Legacy] "$trimmed" -> ${list.length} results: ${list.map((e) => e.description).toList()}');
            return list;
          }
        } else if (jsonMap is Map) {
          debugPrint('⚠️ Google Legacy Autocomplete status=${jsonMap['status']}: ${jsonMap['error_message']}');
        }
      }
    } catch (e) {
      debugPrint('⚠️ Google Places Autocomplete notice: $e');
    }

    // 4. Google Places Text Search (Legacy Web Service)
    try {
      final uri = Uri.parse(
        'https://maps.googleapis.com/maps/api/place/textsearch/json'
        '?query=${Uri.encodeComponent(trimmed)}&language=en&key=$googleApiKey',
      );
      final res = await http.get(uri).timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        final jsonMap = jsonDecode(res.body);
        if (jsonMap is Map &&
            jsonMap['status'] == 'OK' &&
            jsonMap['results'] is List) {
          final results = (jsonMap['results'] as List).whereType<Map>();
          final list = <PlaceSuggestion>[];
          for (final r in results.take(8)) {
            final name = r['name']?.toString().trim() ?? '';
            final formatted = r['formatted_address']?.toString().trim() ?? '';
            final desc = [
              if (name.isNotEmpty) name,
              if (formatted.isNotEmpty &&
                  !formatted.toLowerCase().startsWith(name.toLowerCase()))
                formatted,
            ].join(', ');
            if (desc.isEmpty) continue;
            final geom = r['geometry'] is Map ? r['geometry'] as Map : null;
            final loc = geom?['location'] is Map
                ? geom!['location'] as Map
                : null;
            final lat = (loc?['lat'] as num?)?.toDouble();
            final lng = (loc?['lng'] as num?)?.toDouble();
            list.add(PlaceSuggestion(
              placeId: r['place_id']?.toString() ?? '',
              description: desc,
              mainText: name.isNotEmpty ? name : desc,
              secondaryText: formatted,
              latitude: lat,
              longitude: lng,
            ));
          }
          if (list.isNotEmpty) {
            debugPrint('📍 [AddressSearch][Google Legacy] "$trimmed" -> ${list.length} results: ${list.map((e) => e.description).toList()}');
            return list;
          }
        } else if (jsonMap is Map) {
          debugPrint('⚠️ Google Legacy Autocomplete status=${jsonMap['status']}: ${jsonMap['error_message']}');
        }
      }
    } catch (e) {
      debugPrint('⚠️ Google Places Text Search notice: $e');
    }

    // 5. Fallback: Photon fuzzy geocoder (works with spaces, landmarks & typos)
    final mergedResults = <PlaceSuggestion>[];
    final seenDesc = <String>{};
    void addUnique(PlaceSuggestion s) {
      final key = s.description.trim().toLowerCase();
      if (key.isEmpty || !seenDesc.add(key)) return;
      mergedResults.add(s);
    }

    final queryTokens = trimmed
        .toLowerCase()
        .split(' ')
        .where((t) => t.length >= 2)
        .toList();

    int tokenScore(PlaceSuggestion s) {
      final text = s.description.toLowerCase();
      int score = 0;
      for (final tok in queryTokens) {
        if (text.contains(tok)) score += 2;
      }
      if (queryTokens.isNotEmpty && text.contains(queryTokens.last)) {
        score += 3; // Prioritize matching the landmark/area keyword
      }
      return score;
    }

    final photonResults = (await _fetchPhotonSuggestions(trimmed, limit: 10))
        .where((s) => !_containsArabicOrNonLatinScript(s.description));
    for (final s in photonResults) {
      addUnique(s);
    }

    // If multi-word building/tower query missed the core area/complex keyword in OSM,
    // also search the trailing 1-2 words (e.g. "tower commerzone", "commerzone").
    if (queryTokens.length >= 2) {
      final lastToken = queryTokens.last;
      final hasLastMatch = mergedResults.any(
        (s) => s.description.toLowerCase().contains(lastToken),
      );
      if (!hasLastMatch) {
        final tailTwo =
            '${queryTokens[queryTokens.length - 2]} $lastToken';
        final tailResults = (await _fetchPhotonSuggestions(tailTwo, limit: 8))
            .where((s) => !_containsArabicOrNonLatinScript(s.description));
        for (final s in tailResults) {
          addUnique(s);
        }
        if (mergedResults.every(
          (s) => !s.description.toLowerCase().contains(lastToken),
        )) {
          final lastWordResults =
              (await _fetchPhotonSuggestions(lastToken, limit: 8))
                  .where((s) => !_containsArabicOrNonLatinScript(s.description));
          for (final s in lastWordResults) {
            addUnique(s);
          }
        }
      }
    }

    if (mergedResults.length < 6) {
      // 6. Final Fallback / Supplement up to minimum 6 suggestions: OpenStreetMap Nominatim (English)
      try {
        final uri = Uri.parse(
          'https://nominatim.openstreetmap.org/search'
          '?format=jsonv2&addressdetails=1&accept-language=en&limit=10&q=${Uri.encodeComponent(trimmed)}',
        );
        final res = await http.get(
          uri,
          headers: {
            'User-Agent': 'IDFActivateApp/1.0',
            'Accept-Language': 'en',
          },
        ).timeout(const Duration(seconds: 6));
        if (res.statusCode == 200) {
          final data = jsonDecode(res.body);
          if (data is List) {
            for (final item in data) {
              if (item is! Map) continue;
              final display = item['display_name']?.toString().trim() ?? '';
              if (display.isEmpty) continue;
              final parts = display.split(',');
              final mainText = parts.first.trim();
              final secText = parts.length > 1
                  ? parts.sublist(1).join(',').trim()
                  : '';
              addUnique(PlaceSuggestion(
                placeId: item['place_id']?.toString() ?? '',
                description: display,
                mainText: mainText,
                secondaryText: secText,
                latitude: double.tryParse(item['lat']?.toString() ?? ''),
                longitude: double.tryParse(item['lon']?.toString() ?? ''),
                resolvedPlace: _parseNominatimItem(item),
              ));
            }
          }
        }
      } catch (e) {
        debugPrint('⚠️ Nominatim autocomplete fallback notice: $e');
      }
    }

    if (queryTokens.length >= 2 && mergedResults.length > 1) {
      mergedResults.sort((a, b) => tokenScore(b).compareTo(tokenScore(a)));
    }

    final finalList = mergedResults.take(10).toList();
    debugPrint(
      '📍 [AddressSearch][Fallback OSM] "$trimmed" -> ${finalList.length} results:\n'
      '${finalList.asMap().entries.map((e) => '  ${e.key + 1}. ${e.value.description} (${e.value.latitude}, ${e.value.longitude})').join('\n')}',
    );
    return finalList;
  }

  /// Resolves a selected Google Place ID (or fallback address) into coordinates & details.
  static Future<GeocodedPlaceInfo?> getPlaceDetails(
    PlaceSuggestion suggestion,
  ) async {
    if (suggestion.resolvedPlace != null) {
      return suggestion.resolvedPlace;
    }

    if (suggestion.placeId.isNotEmpty) {
      // 1. Try Google Places API (New) Details
      try {
        final uri = Uri.parse(
          'https://places.googleapis.com/v1/places/${Uri.encodeComponent(suggestion.placeId)}?languageCode=en',
        );
        final res = await http.get(
          uri,
          headers: {
            'X-Goog-Api-Key': googleApiKey,
            'X-Goog-FieldMask':
                'formattedAddress,location,addressComponents',
          },
        ).timeout(const Duration(seconds: 6));
        if (res.statusCode == 200) {
          final jsonMap = jsonDecode(res.body);
          if (jsonMap is Map) {
            final parsed = _parseGoogleV1Place(jsonMap);
            if (parsed != null) return parsed;
          }
        }
      } catch (e) {
        debugPrint('⚠️ Google Place v1 Details notice: $e');
      }

      // 2. Try Google Place Details (Legacy)
      try {
        final uri = Uri.parse(
          'https://maps.googleapis.com/maps/api/place/details/json'
          '?place_id=${Uri.encodeComponent(suggestion.placeId)}'
          '&fields=formatted_address,geometry,address_components'
          '&language=en&key=$googleApiKey',
        );
        final res = await http.get(uri).timeout(const Duration(seconds: 6));
        if (res.statusCode == 200) {
          final jsonMap = jsonDecode(res.body);
          if (jsonMap is Map &&
              jsonMap['status'] == 'OK' &&
              jsonMap['result'] is Map) {
            final parsed = _parseGoogleGeocodeResults([jsonMap['result']]);
            if (parsed != null) return parsed;
          }
        }
      } catch (e) {
        debugPrint('⚠️ Google Place Details notice: $e');
      }
    }

    if (suggestion.latitude != null && suggestion.longitude != null) {
      return GeocodedPlaceInfo(
        latitude: suggestion.latitude!,
        longitude: suggestion.longitude!,
        formattedAddress: suggestion.description,
        country: '',
        countryCode: '',
        state: '',
        city: '',
        pincode: '',
      );
    }

    return geocodeFromAddressFields(address: suggestion.description);
  }

  /// Fetches a Google Static Map thumbnail (hybrid satellite + pin), with OSM tile fallback.
  static Future<({ui.Image? image, bool isGoogleMap})> _fetchMapThumbnail(
    double lat,
    double lng,
  ) async {
    // 1. Try Google Static Maps API (hybrid first, then roadmap)
    for (final mapType in ['hybrid', 'roadmap']) {
      try {
        final uri = Uri.parse(
          'https://maps.googleapis.com/maps/api/staticmap'
          '?center=$lat,$lng&zoom=17&size=300x300&scale=2'
          '&maptype=$mapType&markers=color:red%7C$lat,$lng'
          '&key=$googleApiKey',
        );
        final res = await http.get(uri).timeout(const Duration(seconds: 8));
        if (res.statusCode == 200 && res.bodyBytes.length > 500) {
          final codec = await ui.instantiateImageCodec(res.bodyBytes);
          final frame = await codec.getNextFrame();
          return (image: frame.image, isGoogleMap: true);
        }
      } catch (e) {
        debugPrint('⚠️ Google Static Map ($mapType) notice: $e');
      }
    }

    // 2. Fallback: OpenStreetMap tile at zoom 17
    try {
      const zoom = 17;
      final n = math.pow(2.0, zoom);
      final xTile = ((lng + 180.0) / 360.0 * n).floor();
      final latRad = lat * math.pi / 180.0;
      final yTile = ((1.0 -
                  math.log(math.tan(latRad) + 1.0 / math.cos(latRad)) /
                      math.pi) /
              2.0 *
              n)
          .floor();
      final uri = Uri.parse(
        'https://tile.openstreetmap.org/$zoom/$xTile/$yTile.png',
      );
      final res = await http.get(
        uri,
        headers: {'User-Agent': 'IDFActivateApp/1.0'},
      ).timeout(const Duration(seconds: 6));
      if (res.statusCode == 200 && res.bodyBytes.length > 500) {
        final codec = await ui.instantiateImageCodec(res.bodyBytes);
        final frame = await codec.getNextFrame();
        return (image: frame.image, isGoogleMap: false);
      }
    } catch (e) {
      debugPrint('⚠️ OSM tile fallback notice: $e');
    }

    return (image: null, isGoogleMap: false);
  }

  /// Formats DateTime identically to: "Monday, 07/12/2026 09:46 AM GMT +05:30"
  static String formatStampTimestamp(DateTime dt) {
    const weekdays = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    final weekday = weekdays[dt.weekday - 1];
    final dd = dt.day.toString().padLeft(2, '0');
    final mm = dt.month.toString().padLeft(2, '0');
    final yyyy = dt.year.toString();
    final hr12 =
        (dt.hour % 12 == 0 ? 12 : dt.hour % 12).toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    final amPm = dt.hour >= 12 ? 'PM' : 'AM';
    final offset = dt.timeZoneOffset;
    final sign = offset.isNegative ? '-' : '+';
    final absMinutes = offset.inMinutes.abs();
    final offHrs = (absMinutes ~/ 60).toString().padLeft(2, '0');
    final offMins = (absMinutes % 60).toString().padLeft(2, '0');
    return '$weekday, $dd/$mm/$yyyy $hr12:$min $amPm GMT $sign$offHrs:$offMins';
  }

  /// Fetches live GPS, reverse-geocodes, fetches Google Static Map thumbnail,
  /// and stamps the GPS Map Camera overlay directly onto the photo.
  static Future<StampedPhotoResult> stampPhotoWithCurrentLocation({
    required File originalFile,
    String siteType = 'on_site',
    String? note,
  }) async {
    final coords = await getCurrentLocation();
    final now = DateTime.now();

    // Fetch geocoding + map thumbnail concurrently for speed
    final results = await Future.wait([
      reverseGeocode(coords.latitude, coords.longitude),
      _fetchMapThumbnail(coords.latitude, coords.longitude),
    ]);

    final geo = results[0] as ReverseGeocodedLocation;
    final mapResult = results[1] as ({ui.Image? image, bool isGoogleMap});

    final rawBytes = await originalFile.readAsBytes();
    final origCodec = await ui.instantiateImageCodec(rawBytes);
    final origFrame = await origCodec.getNextFrame();
    final origImg = origFrame.image;

    try {
      // Normalize output dimensions: max 1280px, min width 720px for crisp typography
      double targetW = origImg.width.toDouble();
      double targetH = origImg.height.toDouble();
      final maxDim = math.max(targetW, targetH);
      if (maxDim > 1280.0) {
        final scale = 1280.0 / maxDim;
        targetW = (targetW * scale).roundToDouble();
        targetH = (targetH * scale).roundToDouble();
      } else if (targetW < 720.0) {
        final scale = 720.0 / targetW;
        targetW = 720.0;
        targetH = (targetH * scale).roundToDouble();
      }

      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, targetW, targetH));

      // 1. Draw the original photo filling the canvas
      final paint = Paint()..filterQuality = FilterQuality.high;
      canvas.drawImageRect(
        origImg,
        Rect.fromLTWH(0, 0, origImg.width.toDouble(), origImg.height.toDouble()),
        Rect.fromLTWH(0, 0, targetW, targetH),
        paint,
      );

      // 2. Measure and draw the GPS Map Camera overlay at bottom
      final outerMargin = targetW * 0.026;
      final overlayW = targetW - (outerMargin * 2);
      final gap = overlayW * 0.02;
      final mapBoxW = overlayW * 0.275;
      final infoBoxW = overlayW - mapBoxW - gap;

      final innerPadH = infoBoxW * 0.04;
      final innerPadV = infoBoxW * 0.032;
      final textMaxW = infoBoxW - (innerPadH * 2);

      final titleSize = (infoBoxW * 0.056).clamp(13.0, 32.0);
      final flagSize = (infoBoxW * 0.052).clamp(12.0, 30.0);
      final bodySize = (infoBoxW * 0.036).clamp(9.5, 22.0);
      final badgeTextSize = (infoBoxW * 0.031).clamp(8.5, 18.0);

      final timestampStr = formatStampTimestamp(now);
      final coordsStr =
          'Lat ${coords.latitude.toStringAsFixed(6)}° Long ${coords.longitude.toStringAsFixed(6)}°';
      final effectiveNote = (note != null && note.trim().isNotEmpty)
          ? note.trim()
          : (siteType == 'non_on_site'
              ? 'Non On Site • Captured by GPS Map Camera'
              : 'Captured by GPS Map Camera');

      TextPainter makePainter(
        String text, {
        required double fontSize,
        FontWeight fontWeight = FontWeight.w400,
        int maxLines = 2,
        double height = 1.25,
      }) {
        final tp = TextPainter(
          text: TextSpan(
            text: text,
            style: TextStyle(
              color: Colors.white,
              fontSize: fontSize,
              fontWeight: fontWeight,
              height: height,
            ),
          ),
          textDirection: TextDirection.ltr,
          maxLines: maxLines,
          ellipsis: '...',
        );
        tp.layout(maxWidth: textMaxW);
        return tp;
      }

      final titlePainter = makePainter(
        geo.headline,
        fontSize: titleSize,
        fontWeight: FontWeight.w700,
        maxLines: 1,
        height: 1.15,
      );
      final flagPainter = geo.flagEmoji.isNotEmpty
          ? makePainter(
              geo.flagEmoji,
              fontSize: flagSize,
              maxLines: 1,
              height: 1.1,
            )
          : null;
      final addressPainter = makePainter(
        geo.fullAddress,
        fontSize: bodySize,
        maxLines: 3,
        height: 1.22,
      );
      final coordsPainter = makePainter(
        coordsStr,
        fontSize: bodySize,
        maxLines: 1,
        height: 1.22,
      );
      final datePainter = makePainter(
        timestampStr,
        fontSize: bodySize,
        maxLines: 1,
        height: 1.22,
      );
      final notePainter = makePainter(
        'Note : $effectiveNote',
        fontSize: bodySize,
        maxLines: 1,
        height: 1.22,
      );

      final lineGap = bodySize * 0.25;
      double textBlockHeight = titlePainter.height + lineGap;
      if (flagPainter != null) {
        textBlockHeight += flagPainter.height + lineGap;
      }
      textBlockHeight += addressPainter.height +
          lineGap +
          coordsPainter.height +
          lineGap +
          datePainter.height +
          lineGap +
          notePainter.height;

      final cardHeight = math.max(mapBoxW, textBlockHeight + (innerPadV * 2));
      final cardTop = targetH - outerMargin - cardHeight;
      final mapLeft = outerMargin;
      final infoLeft = outerMargin + mapBoxW + gap;
      final cornerRadius = Radius.circular(targetW * 0.015);

      // 2a. Draw top-right "GPS Map Camera" pill badge just above the info card
      final badgePainter = TextPainter(
        text: TextSpan(
          text: 'GPS Map Camera',
          style: TextStyle(
            color: Colors.white,
            fontSize: badgeTextSize,
            fontWeight: FontWeight.w600,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();

      final badgeIconSize = badgeTextSize * 1.15;
      final badgePadH = badgeTextSize * 0.7;
      final badgePadV = badgeTextSize * 0.42;
      final badgeW = badgePadH * 2 + badgeIconSize + (badgeTextSize * 0.45) + badgePainter.width;
      final badgeH = badgePadV * 2 + math.max(badgePainter.height, badgeIconSize);
      final badgeLeft = infoLeft + infoBoxW - badgeW;
      final badgeTop = cardTop - badgeH - (targetW * 0.006);

      if (badgeTop > 4) {
        final badgeRRect = RRect.fromRectAndRadius(
          Rect.fromLTWH(badgeLeft, badgeTop, badgeW, badgeH),
          Radius.circular(targetW * 0.01),
        );
        canvas.drawRRect(
          badgeRRect,
          Paint()..color = const Color(0xB8000000),
        );

        // Tiny blue/white camera-pin emblem inside badge
        final iconCx = badgeLeft + badgePadH + (badgeIconSize / 2);
        final iconCy = badgeTop + (badgeH / 2);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset(iconCx, iconCy),
              width: badgeIconSize,
              height: badgeIconSize,
            ),
            Radius.circular(badgeIconSize * 0.25),
          ),
          Paint()..color = const Color(0xFF38BDF8),
        );
        canvas.drawCircle(
          Offset(iconCx, iconCy - badgeIconSize * 0.05),
          badgeIconSize * 0.24,
          Paint()..color = Colors.white,
        );

        badgePainter.paint(
          canvas,
          Offset(
            badgeLeft + badgePadH + badgeIconSize + (badgeTextSize * 0.45),
            badgeTop + (badgeH - badgePainter.height) / 2,
          ),
        );
      }

      // 2b. Draw Left Map Thumbnail Card
      final mapRect = Rect.fromLTWH(mapLeft, cardTop, mapBoxW, cardHeight);
      final mapRRect = RRect.fromRectAndRadius(mapRect, cornerRadius);
      canvas.save();
      canvas.clipRRect(mapRRect);

      if (mapResult.image != null) {
        final mImg = mapResult.image!;
        final imgAspect = mImg.width / mImg.height;
        final boxAspect = mapRect.width / mapRect.height;
        Rect srcRect;
        if (imgAspect > boxAspect) {
          final srcW = mImg.height * boxAspect;
          srcRect = Rect.fromLTWH((mImg.width - srcW) / 2, 0, srcW, mImg.height.toDouble());
        } else {
          final srcH = mImg.width / boxAspect;
          srcRect = Rect.fromLTWH(0, (mImg.height - srcH) / 2, mImg.width.toDouble(), srcH);
        }
        canvas.drawImageRect(mImg, srcRect, mapRect, paint);

        if (!mapResult.isGoogleMap) {
          _drawCenterPin(canvas, mapRect.center, mapBoxW * 0.14);
        }
      } else {
        // Stylized dark map grid fallback when offline
        canvas.drawRect(mapRect, Paint()..color = const Color(0xFF1E293B));
        final gridPaint = Paint()
          ..color = const Color(0xFF334155)
          ..strokeWidth = math.max(1.0, mapBoxW * 0.008);
        for (int i = 1; i < 5; i++) {
          final dx = mapRect.left + (mapRect.width * i / 5);
          final dy = mapRect.top + (mapRect.height * i / 5);
          canvas.drawLine(
            Offset(dx, mapRect.top),
            Offset(dx, mapRect.bottom),
            gridPaint,
          );
          canvas.drawLine(
            Offset(mapRect.left, dy),
            Offset(mapRect.right, dy),
            gridPaint,
          );
        }
        _drawCenterPin(canvas, mapRect.center, mapBoxW * 0.16);
      }

      // If not Google Static Map (which already includes "Google" logo), draw subtle label
      if (!mapResult.isGoogleMap) {
        final gFontSize = (mapBoxW * 0.13).clamp(10.0, 22.0);
        final gPainter = TextPainter(
          text: TextSpan(
            text: 'Google',
            style: TextStyle(
              color: Colors.white,
              fontSize: gFontSize,
              fontWeight: FontWeight.w700,
              shadows: const [
                Shadow(color: Colors.black87, blurRadius: 4, offset: Offset(1, 1)),
              ],
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        gPainter.paint(
          canvas,
          Offset(
            mapRect.left + mapBoxW * 0.06,
            mapRect.bottom - gPainter.height - mapBoxW * 0.04,
          ),
        );
      }

      canvas.restore();
      canvas.drawRRect(
        mapRRect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1.0, targetW * 0.0015)
          ..color = Colors.white.withAlpha(65),
      );

      // 2c. Draw Right Dark Translucent Info Card
      final infoRect = Rect.fromLTWH(infoLeft, cardTop, infoBoxW, cardHeight);
      final infoRRect = RRect.fromRectAndRadius(infoRect, cornerRadius);
      canvas.drawRRect(
        infoRRect,
        Paint()..color = const Color(0xB8000000),
      );

      // Paint text lines inside Info Card
      double curY = cardTop + (cardHeight - textBlockHeight) / 2;
      final textX = infoLeft + innerPadH;

      titlePainter.paint(canvas, Offset(textX, curY));
      curY += titlePainter.height + lineGap;

      if (flagPainter != null) {
        flagPainter.paint(canvas, Offset(textX, curY));
        curY += flagPainter.height + lineGap;
      }

      addressPainter.paint(canvas, Offset(textX, curY));
      curY += addressPainter.height + lineGap;

      coordsPainter.paint(canvas, Offset(textX, curY));
      curY += coordsPainter.height + lineGap;

      datePainter.paint(canvas, Offset(textX, curY));
      curY += datePainter.height + lineGap;

      notePainter.paint(canvas, Offset(textX, curY));

      // 3. Export final PNG file to temporary directory
      final picture = recorder.endRecording();
      final stampedImg =
          await picture.toImage(targetW.round(), targetH.round());
      try {
        final byteData =
            await stampedImg.toByteData(format: ui.ImageByteFormat.png);
        if (byteData == null) {
          throw Exception('Failed to encode stamped image.');
        }

        final pngBytes = byteData.buffer.asUint8List();
        final tempDir = await getTemporaryDirectory();
        final baseName = originalFile.uri.pathSegments.isNotEmpty
            ? originalFile.uri.pathSegments.last.replaceAll(RegExp(r'\.[^.]+$'), '')
            : 'evidence_photo';
        final outName = '${baseName}_gps_${now.millisecondsSinceEpoch}.png';
        final outFile = File('${tempDir.path}${Platform.pathSeparator}$outName');
        await outFile.writeAsBytes(pngBytes, flush: true);

        return StampedPhotoResult(
          filePath: outFile.path,
          fileName: outName,
          latitude: coords.latitude,
          longitude: coords.longitude,
          headline: geo.headline,
          fullAddress: geo.fullAddress,
          capturedAt: now.toIso8601String(),
        );
      } finally {
        stampedImg.dispose();
      }
    } finally {
      origImg.dispose();
      mapResult.image?.dispose();
    }
  }

  static void _drawCenterPin(Canvas canvas, Offset center, double radius) {
    final pinPaint = Paint()..color = const Color(0xFFEA4335);
    canvas.drawCircle(
      Offset(center.dx, center.dy - radius * 0.45),
      radius * 0.72,
      pinPaint,
    );
    final path = Path()
      ..moveTo(center.dx - radius * 0.58, center.dy - radius * 0.15)
      ..lineTo(center.dx + radius * 0.58, center.dy - radius * 0.15)
      ..lineTo(center.dx, center.dy + radius * 0.9)
      ..close();
    canvas.drawPath(path, pinPaint);
    canvas.drawCircle(
      Offset(center.dx, center.dy - radius * 0.45),
      radius * 0.28,
      Paint()..color = Colors.white,
    );
  }
}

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
  final String country;
  final String countryCode;
  final String state;
  final String city;
  final String pincode;

  const GeocodedPlaceInfo({
    required this.latitude,
    required this.longitude,
    required this.formattedAddress,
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

  const PlaceSuggestion({
    required this.placeId,
    required this.description,
    required this.mainText,
    required this.secondaryText,
    this.latitude,
    this.longitude,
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

    return GeocodedPlaceInfo(
      latitude: lat,
      longitude: lng,
      formattedAddress: fullAddress,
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
    final city = (addr['city'] ??
            addr['town'] ??
            addr['village'] ??
            addr['suburb'] ??
            addr['state_district'] ??
            '')
        .toString()
        .trim();
    final state = (addr['state'] ?? '').toString().trim();
    final country = (addr['country'] ?? '').toString().trim();
    final countryCode =
        (addr['country_code'] ?? '').toString().trim().toUpperCase();
    final pincode = (addr['postcode'] ?? '').toString().trim();
    final fullAddress = (data['display_name'] ?? '').toString().trim();

    return GeocodedPlaceInfo(
      latitude: lat,
      longitude: lng,
      formattedAddress: fullAddress,
      country: country,
      countryCode: countryCode,
      state: state,
      city: city,
      pincode: pincode,
    );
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
        '?latlng=$lat,$lng&key=$googleApiKey',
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

    // Fallback or supplement pincode via OpenStreetMap Nominatim
    try {
      final uri = Uri.parse(
        'https://nominatim.openstreetmap.org/reverse'
        '?format=jsonv2&lat=$lat&lon=$lng&addressdetails=1',
      );
      final res = await http.get(
        uri,
        headers: {'User-Agent': 'IDFActivateApp/1.0'},
      ).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        if (data is Map) {
          final nom = _parseNominatimItem(
            data,
            fallbackLat: lat,
            fallbackLng: lng,
          );
          if (googlePlace != null && nom != null) {
            return googlePlace.copyWith(
              pincode: googlePlace.pincode.isNotEmpty
                  ? googlePlace.pincode
                  : nom.pincode,
              city: googlePlace.city.isNotEmpty ? googlePlace.city : nom.city,
              state:
                  googlePlace.state.isNotEmpty ? googlePlace.state : nom.state,
              country: googlePlace.country.isNotEmpty
                  ? googlePlace.country
                  : nom.country,
              countryCode: googlePlace.countryCode.isNotEmpty
                  ? googlePlace.countryCode
                  : nom.countryCode,
            );
          }
          if (nom != null) return nom;
        }
      }
    } catch (e) {
      debugPrint('⚠️ Nominatim reverseGeocodePlace notice: $e');
    }

    return googlePlace;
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
        '?address=${Uri.encodeComponent(query)}&key=$googleApiKey',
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

    // 2. Fallback to OpenStreetMap Nominatim search
    if (place == null) {
      try {
        final uri = Uri.parse(
          'https://nominatim.openstreetmap.org/search'
          '?format=jsonv2&addressdetails=1&limit=1&q=${Uri.encodeComponent(query)}',
        );
        final res = await http.get(
          uri,
          headers: {'User-Agent': 'IDFActivateApp/1.0'},
        ).timeout(const Duration(seconds: 8));
        if (res.statusCode == 200) {
          final data = jsonDecode(res.body);
          if (data is List && data.isNotEmpty && data.first is Map) {
            place = _parseNominatimItem(data.first as Map);
          }
        }
      } catch (e) {
        debugPrint('⚠️ Nominatim forward geocode notice: $e');
      }
    }

    // 3. If forward geocode got coordinates for city/region but lacked postal_code,
    // reverse-geocode the center coordinates to prefill pincode.
    if (place != null && place.pincode.isEmpty) {
      final rev = await reverseGeocodePlace(place.latitude, place.longitude);
      if (rev != null && rev.pincode.isNotEmpty) {
        place = place.copyWith(
          pincode: rev.pincode,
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

  /// Fetches Google Maps-style address autocomplete suggestions using the provided API key,
  /// with Google Places API (New) and OpenStreetMap Nominatim fallbacks.
  static Future<List<PlaceSuggestion>> fetchAddressSuggestions(
    String query,
  ) async {
    final trimmed = query.trim();
    if (trimmed.length < 2) return [];

    // 1. Google Places Autocomplete (Legacy Web Service)
    try {
      final uri = Uri.parse(
        'https://maps.googleapis.com/maps/api/place/autocomplete/json'
        '?input=${Uri.encodeComponent(trimmed)}&key=$googleApiKey',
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
          if (list.isNotEmpty) return list;
        }
      }
    } catch (e) {
      debugPrint('⚠️ Google Places Autocomplete notice: $e');
    }

    // 2. Google Places API (New) Autocomplete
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
            body: jsonEncode({'input': trimmed}),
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
          if (list.isNotEmpty) return list;
        }
      }
    } catch (e) {
      debugPrint('⚠️ Google Places v1 Autocomplete notice: $e');
    }

    // 3. Fallback: OpenStreetMap Nominatim search
    try {
      final uri = Uri.parse(
        'https://nominatim.openstreetmap.org/search'
        '?format=jsonv2&addressdetails=1&limit=5&q=${Uri.encodeComponent(trimmed)}',
      );
      final res = await http.get(
        uri,
        headers: {'User-Agent': 'IDFActivateApp/1.0'},
      ).timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        if (data is List) {
          final list = <PlaceSuggestion>[];
          for (final item in data) {
            if (item is! Map) continue;
            final display = item['display_name']?.toString().trim() ?? '';
            if (display.isEmpty) continue;
            final parts = display.split(',');
            final mainText = parts.first.trim();
            final secText = parts.length > 1
                ? parts.sublist(1).join(',').trim()
                : '';
            list.add(PlaceSuggestion(
              placeId: item['place_id']?.toString() ?? '',
              description: display,
              mainText: mainText,
              secondaryText: secText,
              latitude: double.tryParse(item['lat']?.toString() ?? ''),
              longitude: double.tryParse(item['lon']?.toString() ?? ''),
            ));
          }
          return list;
        }
      }
    } catch (e) {
      debugPrint('⚠️ Nominatim autocomplete fallback notice: $e');
    }

    return [];
  }

  /// Resolves a selected Google Place ID (or fallback address) into coordinates & details.
  static Future<GeocodedPlaceInfo?> getPlaceDetails(
    PlaceSuggestion suggestion,
  ) async {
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

    if (suggestion.placeId.isNotEmpty) {
      try {
        final uri = Uri.parse(
          'https://maps.googleapis.com/maps/api/place/details/json'
          '?place_id=${Uri.encodeComponent(suggestion.placeId)}'
          '&fields=formatted_address,geometry,address_components'
          '&key=$googleApiKey',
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

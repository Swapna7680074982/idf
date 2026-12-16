import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:path_provider/path_provider.dart';

import 'location_lookup_service.dart';

class CurrentLocationAddress {
  final String headline;
  final String fullAddress;
  final String countryCode;

  const CurrentLocationAddress({
    required this.headline,
    required this.fullAddress,
    this.countryCode = '',
  });
}

class StampedPhotoResult {
  final String filePath;
  final String fileName;
  final String headline;
  final String fullAddress;
  final String capturedAt;

  const StampedPhotoResult({
    required this.filePath,
    required this.fileName,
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
  static String _countryCodeToFlag(String? code) {
    if (code == null) return '';
    final clean = code.trim().toUpperCase();
    if (clean.length != 2) return '';
    final first = clean.codeUnitAt(0);
    final second = clean.codeUnitAt(1);
    if (first < 65 || first > 90 || second < 65 || second > 90) return '';
    return String.fromCharCode(0x1F1E6 + (first - 65)) +
        String.fromCharCode(0x1F1E6 + (second - 65));
  }

  static String _formatStampTimestamp(DateTime dt) {
    const weekdays = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    final dayName = weekdays[dt.weekday - 1];
    final dd = dt.day.toString().padLeft(2, '0');
    final mm = dt.month.toString().padLeft(2, '0');
    final yyyy = dt.year.toString();
    final hour12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final hh = hour12.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    final amPm = dt.hour >= 12 ? 'PM' : 'AM';
    final offset = dt.timeZoneOffset;
    final sign = offset.isNegative ? '-' : '+';
    final absMin = offset.inMinutes.abs();
    final offH = (absMin ~/ 60).toString().padLeft(2, '0');
    final offM = (absMin % 60).toString().padLeft(2, '0');
    return '$dayName, $dd/$mm/$yyyy $hh:$min $amPm GMT $sign$offH:$offM';
  }

  /// Resolves the device's current address in pure Flutter (`geolocator` + `geocoding`)
  /// for both Android and iOS, and enriches it with `/meta/locations/*` when available.
  static Future<CurrentLocationAddress> getCurrentAddress() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      throw const LocationFetchException(
        'LOCATION_SERVICES_DISABLED',
        'Location services are turned off. Please enable GPS and try again.',
      );
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied) {
      throw const LocationFetchException(
        'PERMISSION_DENIED',
        'Location permission was denied. Please allow location access.',
      );
    }
    if (permission == LocationPermission.deniedForever) {
      throw const LocationFetchException(
        'PERMISSION_DENIED_FOREVER',
        'Location permission is permanently denied. Please enable it in Settings.',
      );
    }

    Position? position;
    try {
      position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 12),
        ),
      );
    } catch (_) {
      position = await Geolocator.getLastKnownPosition();
    }

    if (position == null) {
      throw const LocationFetchException(
        'LOCATION_UNAVAILABLE',
        'Could not acquire current location. Please try again outdoors.',
      );
    }

    List<Placemark> placemarks = const [];
    try {
      final geocoder = Geocoding(locale: const Locale('en', 'US'));
      placemarks = await geocoder.placemarkFromCoordinates(
        position.latitude,
        position.longitude,
      );
    } catch (_) {
      placemarks = const [];
    }

    if (placemarks.isEmpty) {
      throw const LocationFetchException(
        'ADDRESS_UNAVAILABLE',
        'Could not determine an address for your current location.',
      );
    }

    final p = placemarks.first;
    final street = (p.street ?? '').trim();
    final subLocality = (p.subLocality ?? '').trim();
    final thoroughfare = (p.thoroughfare ?? '').trim();
    final area = subLocality.isNotEmpty ? subLocality : thoroughfare;
    final locality = (p.locality ?? '').trim();
    final subAdmin = (p.subAdministrativeArea ?? '').trim();
    final city = locality.isNotEmpty ? locality : subAdmin;
    final region = (p.administrativeArea ?? '').trim();
    final pincode = (p.postalCode ?? '').trim();
    final country = (p.country ?? '').trim();
    var countryCode = (p.isoCountryCode ?? '').trim().toUpperCase();

    bool isUsefulPart(String s) {
      if (s.isEmpty) return false;
      final lower = s.toLowerCase();
      if (lower == 'null' || lower == 'unnamed road' || lower == 'unnamed') {
        return false;
      }
      // Filter Google Plus Codes (e.g. "CVH4+X9M")
      if (RegExp(r'\b[23456789CFGHJMPQRVWX]{4,}\+[23456789CFGHJMPQRVWX]+\b', caseSensitive: false)
          .hasMatch(s)) {
        return false;
      }
      return true;
    }

    final rawParts = <String>[
      if (isUsefulPart(street)) street,
      if (isUsefulPart(area)) area,
      if (isUsefulPart(city)) city,
      if (isUsefulPart(region)) region,
      if (isUsefulPart(pincode)) pincode,
      if (isUsefulPart(country)) country,
    ];
    final formattedParts = <String>[];
    final seen = <String>{};
    for (final part in rawParts) {
      // Split comma-joined segments from Placemark fields so duplicates across
      // street/area/city are removed cleanly.
      for (final seg in part.split(',')) {
        final clean = seg.trim();
        if (!isUsefulPart(clean)) continue;
        final key = clean.toLowerCase();
        if (seen.add(key)) {
          formattedParts.add(clean);
        }
      }
    }
    final formatted = formattedParts.join(', ');

    String apiAddress = '';
    if (area.isNotEmpty || city.isNotEmpty) {
      try {
        final items = await LocationLookupService.searchAreas(
          query: area.isNotEmpty ? area : city,
          city: city,
          region: region,
          country: country,
          countryCode: countryCode,
        );
        if (items.isNotEmpty) {
          final first = items.first;
          if (first.placeId.isNotEmpty) {
            final details =
                await LocationLookupService.getPlaceDetails(first.placeId);
            if (details != null) {
              if (details.formattedAddress.isNotEmpty) {
                apiAddress = details.formattedAddress;
              }
              if (countryCode.isEmpty && details.countryCode.isNotEmpty) {
                countryCode = details.countryCode;
              }
            }
          }
          if (apiAddress.isEmpty && first.description.isNotEmpty) {
            apiAddress = first.description;
          }
        }
      } catch (_) {
        // Keep placemark address if backend lookup is unavailable.
      }
    }

    final finalAddress = formatted.isNotEmpty
        ? formatted
        : (apiAddress.isNotEmpty ? apiAddress : 'Verified On-Site Location');
    final headline = [city, region, country]
        .where((s) => s.isNotEmpty)
        .join(', ');

    return CurrentLocationAddress(
      headline: headline.isNotEmpty
          ? headline
          : (area.isNotEmpty ? area : finalAddress),
      fullAddress: finalAddress,
      countryCode: countryCode,
    );
  }

  /// Resolves current location address for `on_site` photos and overlays the
  /// dark address card directly at the bottom of the photo.
  static Future<StampedPhotoResult> stampPhotoWithCurrentLocation({
    required File originalFile,
    String siteType = 'on_site',
    String? note,
  }) async {
    final addr = await getCurrentAddress();
    final now = DateTime.now();

    final rawBytes = await originalFile.readAsBytes();
    final origCodec = await ui.instantiateImageCodec(rawBytes);
    final origFrame = await origCodec.getNextFrame();
    final origImg = origFrame.image;

    try {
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
      canvas.drawImageRect(
        origImg,
        Rect.fromLTWH(0, 0, origImg.width.toDouble(), origImg.height.toDouble()),
        Rect.fromLTWH(0, 0, targetW, targetH),
        Paint()..filterQuality = FilterQuality.high,
      );

      // 2. Draw dark high-contrast address card at bottom of photo
      final outerMargin = targetW * 0.024;
      final overlayW = targetW - (outerMargin * 2);
      final padH = overlayW * 0.028;
      final padV = overlayW * 0.026;
      final pinBadgeSize = (overlayW * 0.135).clamp(52.0, 96.0);
      final badgeGap = overlayW * 0.024;
      final textMaxW = overlayW - (padH * 2) - pinBadgeSize - badgeGap;

      final titleSize = (overlayW * 0.050).clamp(26.0, 44.0);
      final bodySize = (overlayW * 0.036).clamp(20.0, 33.0);

      TextPainter makePainter(
        String text, {
        required double fontSize,
        FontWeight fontWeight = FontWeight.w500,
        Color color = Colors.white,
        int maxLines = 4,
        double height = 1.28,
      }) {
        final tp = TextPainter(
          text: TextSpan(
            text: text,
            style: TextStyle(
              color: color,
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

      final flagEmoji = _countryCodeToFlag(addr.countryCode);
      final headerText = flagEmoji.isNotEmpty
          ? '${addr.headline}  $flagEmoji'
          : addr.headline;
      final titlePainter = makePainter(
        headerText,
        fontSize: titleSize,
        fontWeight: FontWeight.w700,
        maxLines: 2,
        height: 1.18,
      );
      final addressPainter = makePainter(
        addr.fullAddress,
        fontSize: bodySize,
        fontWeight: FontWeight.w500,
        color: const Color(0xFFF1F5F9),
        maxLines: 4,
        height: 1.28,
      );
      final datePainter = makePainter(
        _formatStampTimestamp(now),
        fontSize: bodySize * 0.90,
        fontWeight: FontWeight.w400,
        color: const Color(0xFFCBD5E1),
        maxLines: 1,
        height: 1.2,
      );

      final lineGap = bodySize * 0.30;
      final textBlockH = titlePainter.height +
          lineGap +
          addressPainter.height +
          lineGap +
          datePainter.height;

      final cardH = math.max(pinBadgeSize + (padV * 2), textBlockH + (padV * 2));
      final cardTop = math.max(outerMargin, targetH - outerMargin - cardH);
      final cornerRadius = Radius.circular(targetW * 0.018);

      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(outerMargin, cardTop, overlayW, cardH),
          cornerRadius,
        ),
        Paint()..color = const Color(0xD90F172A),
      );

      final badgeLeft = outerMargin + padH;
      final badgeTop = cardTop + (cardH - pinBadgeSize) / 2;
      final badgeRect = Rect.fromLTWH(badgeLeft, badgeTop, pinBadgeSize, pinBadgeSize);
      canvas.drawRRect(
        RRect.fromRectAndRadius(badgeRect, Radius.circular(pinBadgeSize * 0.16)),
        Paint()..color = const Color(0xFF1E293B),
      );
      final gridPaint = Paint()
        ..color = const Color(0x3394A3B8)
        ..strokeWidth = 1.2;
      canvas.drawLine(
        Offset(badgeLeft, badgeTop + pinBadgeSize * 0.36),
        Offset(badgeLeft + pinBadgeSize, badgeTop + pinBadgeSize * 0.52),
        gridPaint,
      );
      canvas.drawLine(
        Offset(badgeLeft + pinBadgeSize * 0.44, badgeTop),
        Offset(badgeLeft + pinBadgeSize * 0.34, badgeTop + pinBadgeSize),
        gridPaint,
      );
      _drawPin(
        canvas,
        Offset(badgeLeft + pinBadgeSize / 2, badgeTop + pinBadgeSize / 2),
        pinBadgeSize * 0.24,
      );

      final textX = badgeLeft + pinBadgeSize + badgeGap;
      double curY = cardTop + (cardH - textBlockH) / 2;
      titlePainter.paint(canvas, Offset(textX, curY));
      curY += titlePainter.height + lineGap;

      addressPainter.paint(canvas, Offset(textX, curY));
      curY += addressPainter.height + lineGap;

      datePainter.paint(canvas, Offset(textX, curY));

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
        final outName = '${baseName}_loc_${now.millisecondsSinceEpoch}.png';
        final outFile = File('${tempDir.path}${Platform.pathSeparator}$outName');
        await outFile.writeAsBytes(pngBytes, flush: true);

        return StampedPhotoResult(
          filePath: outFile.path,
          fileName: outName,
          headline: addr.headline,
          fullAddress: addr.fullAddress,
          capturedAt: now.toIso8601String(),
        );
      } finally {
        stampedImg.dispose();
      }
    } finally {
      origImg.dispose();
    }
  }

  static void _drawPin(Canvas canvas, Offset center, double radius) {
    final pinPaint = Paint()..color = const Color(0xFFEA4335);
    canvas.drawCircle(
      Offset(center.dx, center.dy - radius * 0.35),
      radius * 0.72,
      pinPaint,
    );
    final path = Path()
      ..moveTo(center.dx - radius * 0.58, center.dy - radius * 0.05)
      ..lineTo(center.dx + radius * 0.58, center.dy - radius * 0.05)
      ..lineTo(center.dx, center.dy + radius * 0.95)
      ..close();
    canvas.drawPath(path, pinPaint);
    canvas.drawCircle(
      Offset(center.dx, center.dy - radius * 0.35),
      radius * 0.28,
      Paint()..color = Colors.white,
    );
  }
}

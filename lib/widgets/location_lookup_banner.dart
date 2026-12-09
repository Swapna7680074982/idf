import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../core/theme.dart';

class CountryHeaderWithDetectButton extends StatelessWidget {
  final String label;
  final bool isDetecting;
  final VoidCallback onDetectTap;

  const CountryHeaderWithDetectButton({
    super.key,
    this.label = 'Country *',
    required this.isDetecting,
    required this.onDetectTap,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          label,
          style: GoogleFonts.inter(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
        ),
        InkWell(
          onTap: isDetecting ? null : onDetectTap,
          borderRadius: BorderRadius.circular(18),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFFBFDBFE)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (isDetecting) ...[
                  const SizedBox(
                    width: 12,
                    height: 12,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.8,
                      color: AppColors.primaryBlue,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Detecting...',
                    style: GoogleFonts.inter(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primaryBlue,
                    ),
                  ),
                ] else ...[
                  const Icon(
                    Icons.my_location_rounded,
                    size: 13.5,
                    color: AppColors.primaryBlue,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    'Use Current Location',
                    style: GoogleFonts.inter(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primaryBlue,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class ResolvedLocationInfoBox extends StatelessWidget {
  final bool isLoading;
  final double? latitude;
  final double? longitude;
  final String? resolvedAddress;
  final String? resolvedPincode;
  final String currentPincode;
  final VoidCallback? onApplyPincode;
  final VoidCallback? onApplyAddress;
  final String currentAddress;

  const ResolvedLocationInfoBox({
    super.key,
    required this.isLoading,
    this.latitude,
    this.longitude,
    this.resolvedAddress,
    this.resolvedPincode,
    this.currentPincode = '',
    this.onApplyPincode,
    this.onApplyAddress,
    this.currentAddress = '',
  });

  @override
  Widget build(BuildContext context) {
    final hasCoords = latitude != null && longitude != null;
    if (!isLoading && !hasCoords) return const SizedBox.shrink();

    final showApplyPincode = onApplyPincode != null &&
        resolvedPincode != null &&
        resolvedPincode!.isNotEmpty &&
        currentPincode.trim() != resolvedPincode!.trim();

    final showApplyAddress = onApplyAddress != null &&
        resolvedAddress != null &&
        resolvedAddress!.isNotEmpty &&
        currentAddress.trim().isEmpty;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isLoading ? const Color(0xFFEFF6FF) : const Color(0xFFF0FDF4),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isLoading ? const Color(0xFFBFDBFE) : const Color(0xFFBBF7D0),
        ),
      ),
      child: isLoading
          ? Row(
              children: [
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.primaryBlue,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Fetching coordinates, address & pincode...',
                    style: GoogleFonts.inter(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      color: AppColors.primaryBlue,
                    ),
                  ),
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.location_on_rounded,
                      size: 14,
                      color: Color(0xFF16A34A),
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        'Lat ${latitude!.toStringAsFixed(6)}°, Long ${longitude!.toStringAsFixed(6)}°',
                        style: GoogleFonts.inter(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF15803D),
                        ),
                      ),
                    ),
                    if (resolvedPincode != null && resolvedPincode!.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: const Color(0xFF86EFAC)),
                        ),
                        child: Text(
                          'PIN: $resolvedPincode',
                          style: GoogleFonts.inter(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF15803D),
                          ),
                        ),
                      ),
                  ],
                ),
                if (resolvedAddress != null && resolvedAddress!.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    resolvedAddress!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      color: const Color(0xFF166534),
                      height: 1.3,
                    ),
                  ),
                ],
                if (showApplyPincode || showApplyAddress) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      if (showApplyPincode)
                        InkWell(
                          onTap: onApplyPincode,
                          borderRadius: BorderRadius.circular(6),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.primaryBlue,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              'Use Pincode $resolvedPincode',
                              style: GoogleFonts.inter(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      if (showApplyAddress)
                        InkWell(
                          onTap: onApplyAddress,
                          borderRadius: BorderRadius.circular(6),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: AppColors.primaryBlue),
                            ),
                            child: Text(
                              'Fill Address',
                              style: GoogleFonts.inter(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.primaryBlue,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
    );
  }
}

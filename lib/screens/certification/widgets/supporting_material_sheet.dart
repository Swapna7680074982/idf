import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/theme.dart';
import '../../../models/certification_model.dart';
import '../../../services/location_photo_service.dart';
import '../../../widgets/address_autocomplete_field.dart';

Future<EvidenceItem?> showAddSupportingMaterialSheet(
  BuildContext context, {
  required int nextIndex,
}) {
  return showModalBottomSheet<EvidenceItem>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _SupportingMaterialSheet(nextIndex: nextIndex),
  );
}

class _SupportingMaterialSheet extends StatefulWidget {
  final int nextIndex;

  const _SupportingMaterialSheet({required this.nextIndex});

  @override
  State<_SupportingMaterialSheet> createState() =>
      _SupportingMaterialSheetState();
}

class _SupportingMaterialSheetState extends State<_SupportingMaterialSheet> {
  late final TextEditingController _titleController;
  String _siteType = 'on_site'; // 'on_site' | 'non_on_site'
  String _manualAddress = '';
  String _lastSelectedAddress = '';
  double? _manualLat;
  double? _manualLng;
  bool _isResolvingCoords = false;
  String? _addressError;
  String? _coordsError;

  static const _suggestions = [
    'Site Inspection Photo',
    'Facility / Ground Photo',
    'Activity Proof',
    'Policy / Brochure',
  ];

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController();
  }

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  Future<void> _resolveCoordinatesForTypedAddress() async {
    final addr = _manualAddress.trim();
    if (addr.isEmpty) {
      setState(() {
        _addressError = 'Please enter an address for Non On Site.';
      });
      return;
    }
    setState(() {
      _isResolvingCoords = true;
      _addressError = null;
      _coordsError = null;
    });
    final place =
        await LocationPhotoService.geocodeFromAddressFields(address: addr);
    if (!mounted) return;
    setState(() {
      _isResolvingCoords = false;
      if (place != null) {
        _manualLat = place.latitude;
        _manualLng = place.longitude;
        if (place.formattedAddress.isNotEmpty) {
          _manualAddress = place.formattedAddress;
        }
        _lastSelectedAddress = _manualAddress.trim();
        _coordsError = null;
      } else {
        _coordsError =
            'Could not find Lat & Long for this address. Please select a valid address from suggestions.';
      }
    });
  }

  Future<void> _submit() async {
    if (_siteType == 'non_on_site') {
      final addr = _manualAddress.trim();
      if (addr.isEmpty) {
        setState(() {
          _addressError = 'Address is required for Non On Site.';
          _coordsError = 'Latitude & Longitude is required for Non On Site.';
        });
        return;
      }
      if (_manualLat == null || _manualLng == null) {
        await _resolveCoordinatesForTypedAddress();
        if (!mounted || _manualLat == null || _manualLng == null) {
          return;
        }
      }
    }

    final customTitle = _titleController.text.trim();
    final title = customTitle.isNotEmpty
        ? customTitle
        : 'Supporting Material #${widget.nextIndex}';

    Navigator.of(context).pop(
      EvidenceItem(
        id: 'supporting_${DateTime.now().millisecondsSinceEpoch}',
        title: title,
        description: _siteType == 'on_site'
            ? 'On Site supporting material • Photos include GPS & map stamp'
            : 'Non On Site supporting material',
        evidenceKind: 'either',
        willUpload: true,
        isSupportingMaterial: true,
        siteType: _siteType,
        manualAddress: _siteType == 'non_on_site' ? _manualAddress.trim() : '',
        manualLatitude: _siteType == 'non_on_site' ? _manualLat : null,
        manualLongitude: _siteType == 'non_on_site' ? _manualLng : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final screenHeight = MediaQuery.of(context).size.height;

    return Container(
      constraints: BoxConstraints(maxHeight: screenHeight * 0.90),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + bottomInset),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFCBD5E1),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Add Supporting Material',
                style: GoogleFonts.inter(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF0F172A),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Enter material details and select whether it is On Site or Non On Site.',
                style: GoogleFonts.inter(
                  fontSize: 12.5,
                  color: const Color(0xFF64748B),
                ),
              ),
              const SizedBox(height: 16),

              // Supporting Material Title Field
              Text(
                'Supporting Material Name',
                style: GoogleFonts.inter(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF334155),
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _titleController,
                textCapitalization: TextCapitalization.sentences,
                style: GoogleFonts.inter(
                  fontSize: 13.5,
                  color: const Color(0xFF0F172A),
                ),
                decoration: InputDecoration(
                  hintText: 'e.g., Campus Playground Photo, Policy PDF',
                  hintStyle: GoogleFonts.inter(
                    fontSize: 13,
                    color: const Color(0xFF94A3B8),
                  ),
                  filled: true,
                  fillColor: const Color(0xFFF8FAFC),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(
                      color: AppColors.primaryBlue,
                      width: 1.5,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: _suggestions.map((s) {
                  return InkWell(
                    onTap: () {
                      setState(() {
                        _titleController.text = s;
                      });
                    },
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Text(
                        s,
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: const Color(0xFF475569),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 18),

              // Site Option: On Site vs Non On Site
              Text(
                'Location Type',
                style: GoogleFonts.inter(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF334155),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _buildSiteChoiceCard(
                      value: 'on_site',
                      title: 'On Site',
                      subtitle: 'Auto-tags GPS & map stamp on photos',
                      icon: Icons.location_on_rounded,
                      activeColor: const Color(0xFF16A34A),
                      activeBg: const Color(0xFFF0FDF4),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _buildSiteChoiceCard(
                      value: 'non_on_site',
                      title: 'Non On Site',
                      subtitle: 'Manual address entry • No photo stamp',
                      icon: Icons.public_rounded,
                      activeColor: AppColors.primaryBlue,
                      activeBg: const Color(0xFFEFF6FF),
                    ),
                  ),
                ],
              ),
              if (_siteType == 'non_on_site') ...[
                const SizedBox(height: 14),
                AddressAutocompleteField(
                  initialAddress: _manualAddress,
                  label: 'Address *',
                  hintText: 'Search address on Google Maps...',
                  errorText: _addressError,
                  onChanged: (val) {
                    final changedFromSelected =
                        val.trim() != _lastSelectedAddress;
                    setState(() {
                      _manualAddress = val;
                      _addressError = null;
                      _coordsError = null;
                      if (changedFromSelected) {
                        _manualLat = null;
                        _manualLng = null;
                      }
                    });
                  },
                  onPlaceSelected: (addr, lat, lng) {
                    setState(() {
                      _manualAddress = addr;
                      _lastSelectedAddress = addr.trim();
                      _manualLat = lat;
                      _manualLng = lng;
                      _addressError = null;
                      _coordsError = (lat == null || lng == null)
                          ? 'Could not resolve Lat & Long for this selection.'
                          : null;
                    });
                  },
                ),
                const SizedBox(height: 12),
                CoordinatesReadOnlyField(
                  label: 'Latitude & Longitude *',
                  latitude: _manualLat,
                  longitude: _manualLng,
                  isResolving: _isResolvingCoords,
                  errorText: _coordsError,
                  canResolve: _manualAddress.trim().isNotEmpty,
                  onResolveCoordinates: _resolveCoordinatesForTypedAddress,
                ),
              ],
              const SizedBox(height: 20),

              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  onPressed: _isResolvingCoords ? null : _submit,
                  icon: const Icon(Icons.add_circle_outline_rounded, size: 19),
                  label: Text(
                    'Add Supporting Material',
                    style: GoogleFonts.inter(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryBlue,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSiteChoiceCard({
    required String value,
    required String title,
    required String subtitle,
    required IconData icon,
    required Color activeColor,
    required Color activeBg,
  }) {
    final isSelected = _siteType == value;
    return InkWell(
      onTap: () => setState(() => _siteType = value),
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isSelected ? activeBg : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected ? activeColor : const Color(0xFFE2E8F0),
            width: isSelected ? 1.8 : 1.0,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  icon,
                  size: 18,
                  color: isSelected ? activeColor : const Color(0xFF64748B),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    title,
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: isSelected
                          ? activeColor
                          : const Color(0xFF1E293B),
                    ),
                  ),
                ),
                Icon(
                  isSelected
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked,
                  size: 16,
                  color: isSelected ? activeColor : const Color(0xFF94A3B8),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              style: GoogleFonts.inter(
                fontSize: 10.5,
                color: const Color(0xFF64748B),
                height: 1.3,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

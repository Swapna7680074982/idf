import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../core/theme.dart';
import '../services/location_lookup_service.dart';

class MetaLocationValue {
  final String country;
  final String countryCode;
  final String region;
  final String city;
  final String area;
  final String pincode;

  const MetaLocationValue({
    this.country = '',
    this.countryCode = '',
    this.region = '',
    this.city = '',
    this.area = '',
    this.pincode = '',
  });
}

/// Reusable location block powered by `/meta/locations/*` endpoints:
/// Country -> State/Region -> City -> Area -> Pincode.
class MetaLocationSection extends StatefulWidget {
  final String initialCountry;
  final String initialCountryCode;
  final String initialRegion;
  final String initialCity;
  final String initialArea;
  final String initialPincode;
  final bool requireRegion;
  final bool requireCity;
  final bool requireArea;
  final bool requirePincode;
  final ValueChanged<MetaLocationValue> onChanged;

  const MetaLocationSection({
    super.key,
    this.initialCountry = '',
    this.initialCountryCode = '',
    this.initialRegion = '',
    this.initialCity = '',
    this.initialArea = '',
    this.initialPincode = '',
    this.requireRegion = false,
    this.requireCity = true,
    this.requireArea = false,
    this.requirePincode = true,
    required this.onChanged,
  });

  @override
  State<MetaLocationSection> createState() => _MetaLocationSectionState();
}

class _MetaLocationSectionState extends State<MetaLocationSection> {
  late String _country;
  late String _countryCode;
  late String _region;
  late String _city;
  late String _area;
  late final TextEditingController _pincodeController;

  bool _isResolvingCountry = false;
  bool _isResolvingArea = false;

  @override
  void initState() {
    super.initState();
    _country = widget.initialCountry.trim();
    _countryCode = widget.initialCountryCode.trim().toUpperCase();
    _region = widget.initialRegion.trim();
    _city = widget.initialCity.trim();
    _area = widget.initialArea.trim();
    _pincodeController = TextEditingController(text: widget.initialPincode.trim());

    if (_country.isNotEmpty && _countryCode.isEmpty) {
      _hydrateInitialCountryCode();
    }
  }

  @override
  void didUpdateWidget(covariant MetaLocationSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextCountry = widget.initialCountry.trim();
    final nextCountryCode = widget.initialCountryCode.trim().toUpperCase();
    final nextRegion = widget.initialRegion.trim();
    final nextCity = widget.initialCity.trim();
    final nextArea = widget.initialArea.trim();
    final nextPincode = widget.initialPincode.trim();

    if (nextCountry != oldWidget.initialCountry.trim() &&
        nextCountry != _country) {
      _country = nextCountry;
    }
    if (nextCountryCode != oldWidget.initialCountryCode.trim().toUpperCase() &&
        nextCountryCode != _countryCode) {
      _countryCode = nextCountryCode;
    }
    if (nextRegion != oldWidget.initialRegion.trim() && nextRegion != _region) {
      _region = nextRegion;
    }
    if (nextCity != oldWidget.initialCity.trim() && nextCity != _city) {
      _city = nextCity;
    }
    if (nextArea != oldWidget.initialArea.trim() && nextArea != _area) {
      _area = nextArea;
    }
    if (nextPincode != oldWidget.initialPincode.trim() &&
        nextPincode != _pincodeController.text.trim()) {
      _pincodeController.text = nextPincode;
    }
    if (_country.isNotEmpty && _countryCode.isEmpty) {
      _hydrateInitialCountryCode();
    }
  }

  Future<void> _hydrateInitialCountryCode() async {
    final countries = await LocationLookupService.searchCountries(_country);
    if (!mounted || countries.isEmpty) return;
    final exact = countries.where(
      (c) => c.name.trim().toLowerCase() == _country.toLowerCase(),
    );
    final match = exact.isNotEmpty ? exact.first : countries.first;
    if (match.placeId.isEmpty) return;
    final details = await LocationLookupService.getPlaceDetails(match.placeId);
    if (!mounted || details == null || details.countryCode.isEmpty) return;
    setState(() {
      _countryCode = details.countryCode;
    });
    _emitChange();
  }

  @override
  void dispose() {
    _pincodeController.dispose();
    super.dispose();
  }

  void _emitChange() {
    widget.onChanged(
      MetaLocationValue(
        country: _country,
        countryCode: _countryCode,
        region: _region,
        city: _city,
        area: _area,
        pincode: _pincodeController.text.trim(),
      ),
    );
  }

  Future<void> _openLocationSearchSheet({
    required String title,
    required String initialQuery,
    required String searchHint,
    required Future<List<LocationSuggestionItem>> Function(String q) onSearch,
    required Future<void> Function(LocationSuggestionItem item) onSelected,
    bool allowCustom = true,
  }) async {
    final selected = await showModalBottomSheet<LocationSuggestionItem>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _LocationSearchSheet(
        title: title,
        initialQuery: initialQuery,
        searchHint: searchHint,
        onSearch: onSearch,
        allowCustom: allowCustom,
      ),
    );

    if (selected != null && mounted) {
      await onSelected(selected);
    }
  }

  Future<void> _handleCountryTap() async {
    await _openLocationSearchSheet(
      title: 'Search Country',
      initialQuery: _country,
      searchHint: 'Search country (e.g. India)...',
      allowCustom: false,
      onSearch: (q) => LocationLookupService.searchCountries(q),
      onSelected: (item) async {
        setState(() {
          _country = item.name;
          _countryCode = '';
          _region = '';
          _city = '';
          _area = '';
          _pincodeController.clear();
          _isResolvingCountry = item.placeId.isNotEmpty;
        });
        _emitChange();

        if (item.placeId.isNotEmpty) {
          final details =
              await LocationLookupService.getPlaceDetails(item.placeId);
          if (!mounted) return;
          setState(() {
            _isResolvingCountry = false;
            if (details != null) {
              if (details.country.isNotEmpty) _country = details.country;
              if (details.countryCode.isNotEmpty) {
                _countryCode = details.countryCode;
              }
            }
          });
          _emitChange();
        }
      },
    );
  }

  Future<void> _handleRegionTap() async {
    if (_country.isEmpty) {
      _showInfoSnack('Please select a country first');
      return;
    }
    await _openLocationSearchSheet(
      title: 'Search Region / State',
      initialQuery: _region,
      searchHint: 'Search state or region...',
      onSearch: (q) => LocationLookupService.searchRegions(
        query: q,
        country: _country,
        countryCode: _countryCode,
      ),
      onSelected: (item) async {
        setState(() {
          _region = item.name;
          _city = '';
          _area = '';
          _pincodeController.clear();
        });
        _emitChange();

        if (item.placeId.isNotEmpty) {
          final details =
              await LocationLookupService.getPlaceDetails(item.placeId);
          if (!mounted || details == null) return;
          setState(() {
            if (details.region.isNotEmpty) _region = details.region;
            if (_countryCode.isEmpty && details.countryCode.isNotEmpty) {
              _countryCode = details.countryCode;
            }
          });
          _emitChange();
        }
      },
    );
  }

  Future<void> _handleCityTap() async {
    if (_country.isEmpty) {
      _showInfoSnack('Please select a country first');
      return;
    }
    await _openLocationSearchSheet(
      title: 'Search City',
      initialQuery: _city,
      searchHint: 'Search city (e.g. Mumbai, Hyderabad)...',
      onSearch: (q) => LocationLookupService.searchCities(
        query: q,
        region: _region,
        country: _country,
        countryCode: _countryCode,
      ),
      onSelected: (item) async {
        setState(() {
          _city = item.name;
          _area = '';
          _pincodeController.clear();
        });
        _emitChange();

        if (item.placeId.isNotEmpty) {
          final details =
              await LocationLookupService.getPlaceDetails(item.placeId);
          if (!mounted || details == null) return;
          setState(() {
            if (details.city.isNotEmpty) _city = details.city;
            if (_region.isEmpty && details.region.isNotEmpty) {
              _region = details.region;
            }
            if (_country.isEmpty && details.country.isNotEmpty) {
              _country = details.country;
            }
            if (_countryCode.isEmpty && details.countryCode.isNotEmpty) {
              _countryCode = details.countryCode;
            }
            if (details.pincode.isNotEmpty) {
              _pincodeController.text = details.pincode;
            }
          });
          _emitChange();
        }
      },
    );
  }

  Future<void> _handleAreaTap() async {
    if (_city.isEmpty) {
      _showInfoSnack('Please select a city first');
      return;
    }
    await _openLocationSearchSheet(
      title: 'Search Area / Locality',
      initialQuery: _area,
      searchHint: 'Search area in $_city...',
      onSearch: (q) => LocationLookupService.searchAreas(
        query: q,
        city: _city,
        region: _region,
        country: _country,
        countryCode: _countryCode,
      ),
      onSelected: (item) async {
        setState(() {
          _area = item.name;
          _isResolvingArea = item.placeId.isNotEmpty;
        });
        _emitChange();

        LocationPlaceDetails? details;
        if (item.placeId.isNotEmpty) {
          details = await LocationLookupService.getPlaceDetails(item.placeId);
        }

        // Fall back to Endpoint 6 if location.pincode is null/empty on any area
        if (details == null || details.pincode.isEmpty) {
          final fallback = await LocationLookupService.lookupByArea(
            area: details?.area.isNotEmpty == true ? details!.area : item.name,
            city: details?.city.isNotEmpty == true ? details!.city : _city,
            region:
                details?.region.isNotEmpty == true ? details!.region : _region,
            country:
                details?.country.isNotEmpty == true ? details!.country : _country,
            countryCode: details?.countryCode.isNotEmpty == true
                ? details!.countryCode
                : _countryCode,
          );
          if (fallback != null) {
            details = LocationPlaceDetails(
              placeId: details?.placeId.isNotEmpty == true
                  ? details!.placeId
                  : fallback.placeId,
              name: details?.name.isNotEmpty == true
                  ? details!.name
                  : fallback.name,
              formattedAddress: details?.formattedAddress.isNotEmpty == true
                  ? details!.formattedAddress
                  : fallback.formattedAddress,
              country: details?.country.isNotEmpty == true
                  ? details!.country
                  : fallback.country,
              countryCode: details?.countryCode.isNotEmpty == true
                  ? details!.countryCode
                  : fallback.countryCode,
              region: details?.region.isNotEmpty == true
                  ? details!.region
                  : fallback.region,
              city: details?.city.isNotEmpty == true
                  ? details!.city
                  : fallback.city,
              area: details?.area.isNotEmpty == true
                  ? details!.area
                  : fallback.area,
              pincode: details?.pincode.isNotEmpty == true
                  ? details!.pincode
                  : fallback.pincode,
            );
          }
        }

        if (!mounted) return;
        setState(() {
          _isResolvingArea = false;
          if (details != null) {
            if (details.name.isNotEmpty) {
              _area = details.name;
            } else if (item.name.isNotEmpty) {
              _area = item.name;
            } else if (details.area.isNotEmpty) {
              _area = details.area;
            }
            if (_city.isEmpty && details.city.isNotEmpty) _city = details.city;
            if (_region.isEmpty && details.region.isNotEmpty) {
              _region = details.region;
            }
            if (_country.isEmpty && details.country.isNotEmpty) {
              _country = details.country;
            }
            if (_countryCode.isEmpty && details.countryCode.isNotEmpty) {
              _countryCode = details.countryCode;
            }
            if (details.pincode.isNotEmpty) {
              _pincodeController.text = details.pincode;
            }
          }
        });
        _emitChange();
      },
    );
  }

  void _showInfoSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Widget _buildLabel(String text) {
    return Text(
      text,
      style: GoogleFonts.inter(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: AppColors.textPrimary,
      ),
    );
  }

  Widget _buildPickerField({
    required String value,
    required String hint,
    bool isLoading = false,
    required VoidCallback onTap,
    String? Function(String?)? validator,
  }) {
    return FormField<String>(
      key: ValueKey('loc_field_${hint}_$value'),
      initialValue: value,
      validator: validator,
      builder: (state) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InkWell(
              onTap: isLoading ? null : onTap,
              borderRadius: BorderRadius.circular(10),
              child: Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: state.hasError
                        ? const Color(0xFFDC2626)
                        : const Color(0xFFE2E8F0),
                    width: state.hasError ? 1.3 : 1.1,
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        value.isNotEmpty ? value : hint,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 14,
                          fontWeight:
                              value.isNotEmpty ? FontWeight.w500 : FontWeight.w400,
                          color: value.isNotEmpty
                              ? const Color(0xFF0F172A)
                              : const Color(0xFF94A3B8),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (isLoading)
                      const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.primaryBlue,
                        ),
                      )
                    else
                      const Icon(
                        Icons.search_rounded,
                        size: 18,
                        color: Color(0xFF64748B),
                      ),
                  ],
                ),
              ),
            ),
            if (state.hasError && state.errorText != null) ...[
              const SizedBox(height: 5),
              Text(
                state.errorText!,
                style: GoogleFonts.inter(
                  fontSize: 11.5,
                  color: const Color(0xFFDC2626),
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. Country
        _buildLabel('Country *'),
        const SizedBox(height: 6),
        _buildPickerField(
          value: _countryCode.isNotEmpty && _country.isNotEmpty
              ? '$_country ($_countryCode)'
              : _country,
          hint: 'Search country',
          isLoading: _isResolvingCountry,
          onTap: _handleCountryTap,
          validator: (_) =>
              _country.trim().isEmpty ? 'Please select country' : null,
        ),
        const SizedBox(height: 16),

        // 2. State / Region
        _buildLabel(
          widget.requireRegion ? 'Region / State *' : 'Region / State',
        ),
        const SizedBox(height: 6),
        _buildPickerField(
          value: _region,
          hint: 'Search region / state',
          onTap: _handleRegionTap,
          validator: widget.requireRegion
              ? (_) => _region.trim().isEmpty
                  ? 'Please select region / state'
                  : null
              : null,
        ),
        const SizedBox(height: 16),

        // 3. City
        _buildLabel(widget.requireCity ? 'City *' : 'City'),
        const SizedBox(height: 6),
        _buildPickerField(
          value: _city,
          hint: 'Search city',
          onTap: _handleCityTap,
          validator: widget.requireCity
              ? (_) => _city.trim().isEmpty ? 'Please select city' : null
              : null,
        ),
        const SizedBox(height: 16),

        // 4. Area / Locality (Scoped to Selected City)
        _buildLabel(widget.requireArea ? 'Area / Locality *' : 'Area / Locality'),
        const SizedBox(height: 6),
        _buildPickerField(
          value: _area,
          hint: _city.isNotEmpty
              ? 'Search area / locality in $_city'
              : 'Search city first, then search area',
          isLoading: _isResolvingArea,
          onTap: _handleAreaTap,
          validator: widget.requireArea
              ? (_) => _area.trim().isEmpty ? 'Please select area' : null
              : null,
        ),
        const SizedBox(height: 16),

        // 5. Pincode
        _buildLabel(
          widget.requirePincode
              ? 'Pincode / Postal Code *'
              : 'Pincode / Postal Code',
        ),
        const SizedBox(height: 6),
        TextFormField(
          controller: _pincodeController,
          keyboardType: TextInputType.text,
          textInputAction: TextInputAction.done,
          onChanged: (_) => _emitChange(),
          decoration: const InputDecoration(
            hintText: 'e.g. 400050 or W1A 1AA',
          ),
          validator: widget.requirePincode
              ? (val) => val == null || val.trim().isEmpty
                  ? 'Please enter pincode / postal code'
                  : null
              : null,
        ),
      ],
    );
  }
}

class _LocationSearchSheet extends StatefulWidget {
  final String title;
  final String initialQuery;
  final String searchHint;
  final Future<List<LocationSuggestionItem>> Function(String q) onSearch;
  final bool allowCustom;

  const _LocationSearchSheet({
    required this.title,
    required this.initialQuery,
    required this.searchHint,
    required this.onSearch,
    this.allowCustom = true,
  });

  @override
  State<_LocationSearchSheet> createState() => _LocationSearchSheetState();
}

class _LocationSearchSheetState extends State<_LocationSearchSheet> {
  late final TextEditingController _searchController;
  Timer? _debounce;
  int _reqSeq = 0;
  bool _isLoading = false;
  bool _hasSearched = false;
  List<LocationSuggestionItem> _results = [];

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(text: widget.initialQuery);
    _runSearch(widget.initialQuery, immediate: true);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _runSearch(String query, {bool immediate = false}) {
    _debounce?.cancel();
    final trimmed = query.trim();

    Future<void> execute() async {
      final seq = ++_reqSeq;
      if (mounted) {
        setState(() => _isLoading = true);
      }
      final items = await widget.onSearch(trimmed);
      if (!mounted || seq != _reqSeq) return;
      setState(() {
        _isLoading = false;
        _hasSearched = true;
        _results = items;
      });
    }

    if (immediate) {
      execute();
    } else {
      _debounce = Timer(const Duration(milliseconds: 300), execute);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final typed = _searchController.text.trim();
    final showCustomFallback = widget.allowCustom &&
        typed.isNotEmpty &&
        !_isLoading &&
        !_results.any((r) => r.name.toLowerCase() == typed.toLowerCase());

    return Container(
      height: MediaQuery.of(context).size.height * 0.72 +
          (bottomInset > 0 ? 40 : 0),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      padding: EdgeInsets.fromLTRB(16, 10, 16, 12 + bottomInset),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFFCBD5E1),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.title,
                  style: GoogleFonts.inter(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close_rounded, color: Color(0xFF64748B)),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _searchController,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            onChanged: (val) => _runSearch(val),
            decoration: InputDecoration(
              hintText: widget.searchHint,
              prefixIcon: const Icon(
                Icons.search_rounded,
                color: AppColors.primaryBlue,
                size: 20,
              ),
              suffixIcon: _isLoading
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.primaryBlue,
                        ),
                      ),
                    )
                  : (_searchController.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () {
                            _searchController.clear();
                            _runSearch('', immediate: true);
                          },
                        )
                      : null),
              filled: true,
              fillColor: const Color(0xFFF8FAFC),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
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
          const SizedBox(height: 10),
          Expanded(
            child: _results.isEmpty && !showCustomFallback
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        _isLoading
                            ? 'Searching...'
                            : (_hasSearched && typed.isNotEmpty
                                ? 'No matching results for "$typed"'
                                : 'Type to search locations'),
                        textAlign: TextAlign.center,
                        style: GoogleFonts.inter(
                          fontSize: 13.5,
                          color: const Color(0xFF64748B),
                        ),
                      ),
                    ),
                  )
                : ListView.separated(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    itemCount: _results.length + (showCustomFallback ? 1 : 0),
                    separatorBuilder: (_, _) =>
                        const Divider(height: 1, color: Color(0xFFF1F5F9)),
                    itemBuilder: (context, index) {
                      if (index >= _results.length) {
                        return ListTile(
                          leading: const Icon(
                            Icons.edit_location_alt_outlined,
                            color: AppColors.primaryBlue,
                            size: 20,
                          ),
                          title: Text(
                            'Use "$typed"',
                            style: GoogleFonts.inter(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.primaryBlue,
                            ),
                          ),
                          onTap: () => Navigator.of(context).pop(
                            LocationSuggestionItem(
                              placeId: '',
                              name: typed,
                              description: typed,
                            ),
                          ),
                        );
                      }

                      final item = _results[index];
                      return ListTile(
                        dense: true,
                        leading: const Icon(
                          Icons.location_on_outlined,
                          color: AppColors.primaryBlue,
                          size: 20,
                        ),
                        title: Text(
                          item.name,
                          style: GoogleFonts.inter(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        subtitle: item.secondaryText != null
                            ? Text(
                                item.secondaryText!,
                                style: GoogleFonts.inter(
                                  fontSize: 11.5,
                                  color: const Color(0xFF64748B),
                                ),
                              )
                            : null,
                        onTap: () => Navigator.of(context).pop(item),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

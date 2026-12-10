import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/theme.dart';
import '../../../core/capitalization_formatter.dart';
import '../../../data/countries_data.dart';
import '../../../models/certification_model.dart';
import '../../../models/meta_models.dart';
import '../../../services/location_photo_service.dart';
import '../../../services/metadata_service.dart';
import '../../../widgets/country_phone_input_field.dart';
import '../../../widgets/location_lookup_banner.dart';
import '../../../widgets/searchable_selection_sheet.dart';
import '../../../core/validators.dart';

class Step2InstitutionDetails extends StatefulWidget {
  final CertificationApplicationModel model;
  final VoidCallback onContinue;
  final VoidCallback onBack;

  const Step2InstitutionDetails({
    super.key,
    required this.model,
    required this.onContinue,
    required this.onBack,
  });

  @override
  State<Step2InstitutionDetails> createState() =>
      _Step2InstitutionDetailsState();
}

class _Step2InstitutionDetailsState extends State<Step2InstitutionDetails> {
  final _formKey = GlobalKey<FormState>();

  late TextEditingController _nameController;
  late TextEditingController _addressController;
  late TextEditingController _contactPersonController;
  late TextEditingController _phoneController;
  late TextEditingController _emailController;
  late TextEditingController _regionTextController;
  late TextEditingController _cityTextController;
  late TextEditingController _pincodeController;

  Country? _selectedCountry;
  Region? _selectedRegion;
  City? _selectedCity;

  List<Country> _countries = [];
  List<Region> _regions = [];
  List<City> _cities = [];

  bool _isLoadingCountries = false;
  bool _isLoadingRegions = false;
  bool _isLoadingCities = false;
  String? _countriesError;

  final Map<String, TextEditingController> _dynamicControllers = {};
  final Map<String, String?> _dynamicSelects = {};

  Country _contactPhoneCountry = CountryData.defaultCountry;

  bool _isDetectingLocation = false;
  bool _isProgrammaticLocationUpdate = false;
  bool _isResolvingGeocode = false;
  double? _resolvedLat;
  double? _resolvedLng;
  String? _resolvedArea;
  String? _resolvedPincode;
  String? _lastAutoFilledPincode;
  String? _pendingDetectedRegion;
  String? _pendingDetectedCity;
  int _geocodeSeq = 0;
  Timer? _geocodeDebounce;

  @override
  void initState() {
    super.initState();
    _nameController =
        TextEditingController(text: widget.model.institutionName);
    _addressController = TextEditingController(text: widget.model.address);
    _contactPersonController =
        TextEditingController(text: widget.model.contactPerson);

    final rawPhone = widget.model.contactPhone.trim();
    if (rawPhone.startsWith('+')) {
      final parts = rawPhone.split(' ');
      if (parts.length > 1) {
        _contactPhoneCountry = CountryData.findByPhoneCode(parts.first);
        _phoneController = TextEditingController(
          text: parts.sublist(1).join('').replaceAll(RegExp(r'\D'), ''),
        );
      } else {
        final match = kAllCountries.firstWhere(
          (c) => rawPhone.startsWith(c.phoneCode),
          orElse: () => CountryData.defaultCountry,
        );
        _contactPhoneCountry = match;
        _phoneController = TextEditingController(
          text: rawPhone.substring(match.phoneCode.length).replaceAll(RegExp(r'\D'), ''),
        );
      }
    } else {
      _phoneController =
          TextEditingController(text: rawPhone.replaceAll(RegExp(r'\D'), ''));
    }

    _emailController =
        TextEditingController(text: widget.model.contactEmail);
    _regionTextController =
        TextEditingController(text: widget.model.regionState);
    _cityTextController =
        TextEditingController(text: widget.model.city);
    _pincodeController =
        TextEditingController(text: widget.model.pincode);
    _resolvedLat = widget.model.latitude;
    _resolvedLng = widget.model.longitude;

    _addressController.addListener(_onLocationTextChanged);
    _regionTextController.addListener(_onLocationTextChanged);
    _cityTextController.addListener(_onCityTextChanged);

    _loadCountries();

    // Initialize dynamic fields from category config
    final dynamicFields = widget.model.categoryConfig?.detailFields ?? [];
    for (final field in dynamicFields) {
      final existingVal = widget.model.detailFieldValues[field.fieldKey]?.toString();
      if (field.inputType == 'select') {
        _dynamicSelects[field.fieldKey] = existingVal != null && field.options.contains(existingVal)
            ? existingVal
            : null;
      } else {
        _dynamicControllers[field.fieldKey] = TextEditingController(
          text: existingVal ?? '',
        );
      }
    }
  }

  Future<void> _loadCountries() async {
    setState(() {
      _isLoadingCountries = true;
      _countriesError = null;
    });

    try {
      final countries = await MetadataService.getCountries();
      if (mounted) {
        setState(() {
          _countries = countries;
          _isLoadingCountries = false;

          if (widget.model.countryId != null && widget.model.countryId! > 0) {
            final matches = _countries.where((c) => c.id == widget.model.countryId);
            if (matches.isNotEmpty) {
              _selectedCountry = matches.first;
            }
          }
          if (_selectedCountry == null && widget.model.country.trim().isNotEmpty) {
            final target = widget.model.country.trim().toLowerCase();
            final matches = _countries.where(
              (c) => c.name.trim().toLowerCase() == target,
            );
            if (matches.isNotEmpty) {
              _selectedCountry = matches.first;
            }
          }
          if (_selectedCountry == null && widget.model.country.trim().isNotEmpty) {
            final target = widget.model.country.trim().toLowerCase();
            final matches = _countries.where(
              (c) => c.name.trim().toLowerCase().contains(target) || target.contains(c.name.trim().toLowerCase()),
            );
            if (matches.isNotEmpty) {
              _selectedCountry = matches.first;
            }
          }
          if (_selectedCountry == null && widget.model.country.trim().isNotEmpty) {
            final customCountry = Country(
              id: widget.model.countryId != null && widget.model.countryId! > 0
                  ? widget.model.countryId!
                  : -1,
              isoCode: '',
              name: widget.model.country.trim(),
              phoneCode: '',
            );
            _countries.insert(0, customCountry);
            _selectedCountry = customCountry;
          }

          if (_selectedCountry != null) {
            widget.model.country = _selectedCountry!.name;
            if (_selectedCountry!.id > 0) {
              widget.model.countryId = _selectedCountry!.id;
              _loadRegions(_selectedCountry!.id);
            }
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoadingCountries = false;
          _countriesError = 'Failed to load countries: ${e.toString()}';
        });
      }
    }
  }

  Future<void> _loadRegions(int countryId) async {
    setState(() {
      _isLoadingRegions = true;
      _regions = [];
      _selectedRegion = null;
      _cities = [];
      _selectedCity = null;
    });

    try {
      final regions = await MetadataService.getRegions(countryId);
      if (mounted) {
        int? regionIdForCities;
        setState(() {
          _regions = regions;
          _isLoadingRegions = false;
          if (_regions.isNotEmpty) {
            final targetRegion = (_pendingDetectedRegion ?? widget.model.regionState).trim();
            final regionIdTarget = _pendingDetectedRegion != null ? null : widget.model.regionId;
            _pendingDetectedRegion = null;

            // 1. Try match by regionId
            if (regionIdTarget != null && regionIdTarget > 0) {
              final matches = _regions.where((r) => r.id == regionIdTarget);
              if (matches.isNotEmpty) {
                _selectedRegion = matches.first;
              }
            }

            // 2. Try exact trimmed case-insensitive match
            if (_selectedRegion == null && targetRegion.isNotEmpty) {
              final target = targetRegion.toLowerCase();
              final matches = _regions.where(
                (r) => r.name.trim().toLowerCase() == target,
              );
              if (matches.isNotEmpty) {
                _selectedRegion = matches.first;
              }
            }

            // 3. Try contains/starts-with in either direction
            if (_selectedRegion == null && targetRegion.isNotEmpty) {
              final target = targetRegion.toLowerCase();
              final matches = _regions.where((r) {
                final rName = r.name.trim().toLowerCase();
                return rName.contains(target) || target.contains(rName);
              });
              if (matches.isNotEmpty) {
                _selectedRegion = matches.first;
              }
            }

            // 4. Synthetic fallback: insert at top so the dropdown is prefilled and displays it!
            if (_selectedRegion == null && targetRegion.isNotEmpty) {
              final customRegion = Region(
                id: regionIdTarget != null && regionIdTarget > 0
                    ? regionIdTarget
                    : -1,
                name: targetRegion,
              );
              _regions.insert(0, customRegion);
              _selectedRegion = customRegion;
            }

            if (_selectedRegion != null) {
              _isProgrammaticLocationUpdate = true;
              _regionTextController.text = _selectedRegion!.name;
              _isProgrammaticLocationUpdate = false;
              widget.model.regionState = _selectedRegion!.name;
              if (_selectedRegion!.id > 0) {
                widget.model.regionId = _selectedRegion!.id;
                regionIdForCities = _selectedRegion!.id;
              }
            }
          } else {
            final fallbackRegion = (_pendingDetectedRegion ?? widget.model.regionState).trim();
            _pendingDetectedRegion = null;
            if (fallbackRegion.isNotEmpty) {
              _isProgrammaticLocationUpdate = true;
              _regionTextController.text = fallbackRegion;
              _isProgrammaticLocationUpdate = false;
              widget.model.regionState = fallbackRegion;
            }
            if (!_isDetectingLocation && _selectedCountry != null) {
              _scheduleGeocodeFromFields(immediate: true);
            }
          }
        });
        if (regionIdForCities != null) {
          await _loadCities(regionIdForCities!);
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoadingRegions = false;
          if (widget.model.regionState.trim().isNotEmpty) {
            _regionTextController.text = widget.model.regionState.trim();
          }
        });
      }
    }
  }

  Future<void> _loadCities(int regionId) async {
    setState(() {
      _isLoadingCities = true;
      _cities = [];
      _selectedCity = null;
    });

    try {
      final cities = await MetadataService.getCities(regionId);
      if (mounted) {
        setState(() {
          _cities = cities;
          _isLoadingCities = false;
          if (_cities.isNotEmpty) {
            final targetCity = (_pendingDetectedCity ?? widget.model.city).trim();
            final cityIdTarget = _pendingDetectedCity != null ? null : widget.model.cityId;
            _pendingDetectedCity = null;

            // 1. Try match by cityId
            if (cityIdTarget != null && cityIdTarget > 0) {
              final matches = _cities.where((c) => c.id == cityIdTarget);
              if (matches.isNotEmpty) {
                _selectedCity = matches.first;
              }
            }

            // 2. Try exact trimmed case-insensitive match
            if (_selectedCity == null && targetCity.isNotEmpty) {
              final target = targetCity.toLowerCase();
              final matches = _cities.where(
                (c) => c.name.trim().toLowerCase() == target,
              );
              if (matches.isNotEmpty) {
                _selectedCity = matches.first;
              }
            }

            // 3. Try contains/starts-with in either direction
            if (_selectedCity == null && targetCity.isNotEmpty) {
              final target = targetCity.toLowerCase();
              final matches = _cities.where((c) {
                final cName = c.name.trim().toLowerCase();
                return cName.contains(target) || target.contains(cName);
              });
              if (matches.isNotEmpty) {
                _selectedCity = matches.first;
              }
            }

            // 4. Synthetic fallback: insert at top so dropdown displays it!
            if (_selectedCity == null && targetCity.isNotEmpty) {
              final customCity = City(
                id: cityIdTarget != null && cityIdTarget > 0
                    ? cityIdTarget
                    : -1,
                name: targetCity,
                pincode: widget.model.pincode.isNotEmpty ? widget.model.pincode : null,
              );
              _cities.insert(0, customCity);
              _selectedCity = customCity;
            }

            if (_selectedCity != null) {
              _isProgrammaticLocationUpdate = true;
              _cityTextController.text = _selectedCity!.name;
              _isProgrammaticLocationUpdate = false;
              widget.model.city = _selectedCity!.name;
              if (_selectedCity!.id > 0) {
                widget.model.cityId = _selectedCity!.id;
              }
            }
          } else {
            final fallbackCity = (_pendingDetectedCity ?? widget.model.city).trim();
            _pendingDetectedCity = null;
            if (fallbackCity.isNotEmpty) {
              _isProgrammaticLocationUpdate = true;
              _cityTextController.text = fallbackCity;
              _isProgrammaticLocationUpdate = false;
              widget.model.city = fallbackCity;
            }
          }
          if (!_isDetectingLocation &&
              _selectedCountry != null &&
              (_selectedCity != null || _cityTextController.text.trim().isNotEmpty)) {
            _scheduleGeocodeFromFields(immediate: true);
          }
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoadingCities = false;
          if (widget.model.city.trim().isNotEmpty) {
            _cityTextController.text = widget.model.city.trim();
          }
        });
      }
    }
  }

  void _clearResolvedPincode() {
    _geocodeDebounce?.cancel();
    ++_geocodeSeq;
    _pincodeController.clear();
    widget.model.pincode = '';
    _lastAutoFilledPincode = null;
    _resolvedPincode = null;
    _resolvedLat = null;
    _resolvedLng = null;
    _resolvedArea = null;
    _isResolvingGeocode = false;
    widget.model.latitude = null;
    widget.model.longitude = null;
  }

  void _onCityTextChanged() {
    if (_isDetectingLocation || _isProgrammaticLocationUpdate) return;
    setState(() {
      _clearResolvedPincode();
    });
    _scheduleGeocodeFromFields(immediate: false, forceOverwritePincode: true);
  }

  void _onLocationTextChanged() {
    if (_isDetectingLocation || _isProgrammaticLocationUpdate) return;
    _scheduleGeocodeFromFields(immediate: false, forceOverwritePincode: true);
  }

  void _scheduleGeocodeFromFields({
    bool immediate = false,
    bool forceOverwritePincode = false,
  }) {
    _geocodeDebounce?.cancel();
    final country = _selectedCountry?.name.trim() ?? '';
    final state =
        (_selectedRegion?.name ?? _regionTextController.text).trim();
    final city = (_selectedCity?.name ?? _cityTextController.text).trim();
    final address = _addressController.text.trim();

    if (country.isEmpty || address.isEmpty) {
      return;
    }

    Future<void> runLookup() async {
      final seq = ++_geocodeSeq;
      if (mounted) {
        setState(() => _isResolvingGeocode = true);
      }

      final place = await LocationPhotoService.geocodeFromAddressFields(
        address: address,
        city: city,
        state: state,
        country: country,
      );

      if (!mounted || seq != _geocodeSeq) return;
      setState(() {
        _isResolvingGeocode = false;
        if (place != null) {
          _resolvedLat = place.latitude;
          _resolvedLng = place.longitude;
          _resolvedArea = place.area;
          _resolvedPincode = place.pincode;
          widget.model.latitude = place.latitude;
          widget.model.longitude = place.longitude;

          final curPin = _pincodeController.text.trim();
          if (place.pincode.isNotEmpty &&
              (curPin.isEmpty ||
                  curPin == _lastAutoFilledPincode ||
                  forceOverwritePincode)) {
            _pincodeController.text = place.pincode;
            widget.model.pincode = place.pincode;
            _lastAutoFilledPincode = place.pincode;
          }
        }
      });
    }

    if (immediate) {
      runLookup();
    } else {
      _geocodeDebounce = Timer(const Duration(milliseconds: 700), runLookup);
    }
  }

  Future<void> _detectCurrentLocation() async {
    if (_isDetectingLocation) return;
    setState(() {
      _isDetectingLocation = true;
    });

    try {
      final coords = await LocationPhotoService.getCurrentLocation();
      final place = await LocationPhotoService.reverseGeocodePlace(
        coords.latitude,
        coords.longitude,
      );

      if (!mounted) return;
      if (place == null) {
        setState(() => _isDetectingLocation = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not resolve address from your current location.'),
            backgroundColor: Colors.redAccent,
          ),
        );
        return;
      }

      Country? matchedCountry;
      if (place.countryCode.isNotEmpty) {
        final codeTarget = place.countryCode.toLowerCase();
        final matches = _countries.where(
          (c) => c.isoCode.trim().toLowerCase() == codeTarget,
        );
        if (matches.isNotEmpty) matchedCountry = matches.first;
      }
      if (matchedCountry == null && place.country.isNotEmpty) {
        final nameTarget = place.country.trim().toLowerCase();
        final matches = _countries.where(
          (c) =>
              c.name.trim().toLowerCase() == nameTarget ||
              c.name.trim().toLowerCase().contains(nameTarget) ||
              nameTarget.contains(c.name.trim().toLowerCase()),
        );
        if (matches.isNotEmpty) matchedCountry = matches.first;
      }
      if (matchedCountry == null && place.country.isNotEmpty) {
        matchedCountry = Country(
          id: -1,
          isoCode: place.countryCode,
          name: place.country,
          phoneCode: '',
        );
        _countries.insert(0, matchedCountry);
      }

      final detectedArea = place.area.isNotEmpty
          ? place.area
          : (place.city.isNotEmpty ? place.city : place.formattedAddress);

      setState(() {
        _resolvedLat = place.latitude;
        _resolvedLng = place.longitude;
        _resolvedArea = detectedArea;
        _resolvedPincode = place.pincode;
        widget.model.latitude = place.latitude;
        widget.model.longitude = place.longitude;

        if (detectedArea.isNotEmpty) {
          _addressController.text = detectedArea;
          widget.model.address = detectedArea;
        }

        if (place.pincode.isNotEmpty) {
          _pincodeController.text = place.pincode;
          widget.model.pincode = place.pincode;
          _lastAutoFilledPincode = place.pincode;
        }

        if (matchedCountry != null) {
          _selectedCountry = matchedCountry;
          widget.model.country = matchedCountry.name;
          widget.model.countryId =
              matchedCountry.id > 0 ? matchedCountry.id : null;
        }

        _pendingDetectedRegion = place.state;
        _pendingDetectedCity = place.city;
        if (place.state.isNotEmpty) {
          _regionTextController.text = place.state;
          widget.model.regionState = place.state;
        }
        if (place.city.isNotEmpty) {
          _cityTextController.text = place.city;
          widget.model.city = place.city;
        }
      });

      if (matchedCountry != null && matchedCountry.id > 0) {
        await _loadRegions(matchedCountry.id);
      }

      if (mounted) {
        setState(() => _isDetectingLocation = false);
      }
    } on LocationFetchException catch (e) {
      if (mounted) {
        setState(() => _isDetectingLocation = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.message),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isDetectingLocation = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to detect location: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    _geocodeDebounce?.cancel();
    _addressController.removeListener(_onLocationTextChanged);
    _regionTextController.removeListener(_onLocationTextChanged);
    _cityTextController.removeListener(_onCityTextChanged);
    _nameController.dispose();
    _addressController.dispose();
    _contactPersonController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _regionTextController.dispose();
    _cityTextController.dispose();
    _pincodeController.dispose();
    for (final ctrl in _dynamicControllers.values) {
      ctrl.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (_selectedCountry == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select a country'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    final regionName = _selectedRegion?.name ?? _regionTextController.text.trim();
    if (regionName.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select or enter region / state'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    final cityName = _selectedCity?.name ?? _cityTextController.text.trim();
    if (cityName.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select or enter city'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    final pincodeVal = _pincodeController.text.trim();
    if (pincodeVal.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter pincode / postal code'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    if (_formKey.currentState?.validate() ?? true) {
      widget.model.institutionName = _nameController.text.trim();
      widget.model.address = _addressController.text.trim();
      widget.model.country = _selectedCountry?.name ?? '';
      widget.model.countryId = _selectedCountry?.id;
      widget.model.regionState = regionName;
      widget.model.regionId = _selectedRegion?.id;
      widget.model.city = cityName;
      widget.model.cityId = _selectedCity?.id;
      widget.model.pincode = pincodeVal;
      widget.model.latitude = _resolvedLat;
      widget.model.longitude = _resolvedLng;
      widget.model.contactPerson = _contactPersonController.text.trim();
      final phoneDigits = _phoneController.text.trim();
      widget.model.contactPhone = phoneDigits.isNotEmpty
          ? '${_contactPhoneCountry.phoneCode} $phoneDigits'
          : '';
      widget.model.contactEmail = _emailController.text.trim();

      // Save dynamic fields
      final dynamicFields = widget.model.categoryConfig?.detailFields ?? [];
      for (final field in dynamicFields) {
        if (field.inputType == 'select') {
          widget.model.detailFieldValues[field.fieldKey] = _dynamicSelects[field.fieldKey];
        } else {
          final val = _dynamicControllers[field.fieldKey]?.text.trim();
          widget.model.detailFieldValues[field.fieldKey] = val;
        }
      }

      widget.onContinue();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter all required institution details'),
          backgroundColor: Color(0xFFEF4444),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Widget _buildHeader() {
    final category = widget.model.institutionTypeTitle.isNotEmpty
        ? widget.model.institutionTypeTitle.replaceAll('🏢', '').trim().toUpperCase()
        : 'WORKPLACE / WORKSITE / OFFICE / HOSPITAL';

    return Container(
      width: double.infinity,
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16.0, 6.0, 16.0, 12.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Circular Back Button
          InkWell(
            onTap: widget.onBack,
            borderRadius: BorderRadius.circular(20),
            child: Container(
              width: 36,
              height: 36,
              decoration: const BoxDecoration(
                color: Color(0xFFF1F5F9),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.arrow_back_rounded,
                size: 18,
                color: Color(0xFF0F172A),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(
                Icons.apartment_rounded,
                size: 13,
                color: Color(0xFF64748B),
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  category,
                  style: GoogleFonts.inter(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF64748B),
                    letterSpacing: 0.8,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Institution Details',
            style: GoogleFonts.inter(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF0F172A),
              letterSpacing: -0.4,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeader(),
            Expanded(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16.0, 4.0, 16.0, 24.0),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildFieldLabel('Institution Name *'),
                      _buildTextField(
                        controller: _nameController,
                        hintText: 'Full official name',
                        capitalizeWords: true,
                        validator: (v) =>
                            v == null || v.trim().isEmpty ? 'Please enter institution name' : null,
                      ),
                      const SizedBox(height: 16),

                      _buildFieldLabel('Address / Area *'),
                      _buildTextField(
                        controller: _addressController,
                        hintText: 'Area, street address',
                        validator: (v) =>
                            v == null || v.trim().isEmpty ? 'Please enter address / area' : null,
                      ),
                      const SizedBox(height: 16),

                      CountryHeaderWithDetectButton(
                        label: 'Country *',
                        isDetecting: _isDetectingLocation,
                        onDetectTap: _detectCurrentLocation,
                      ),
                      const SizedBox(height: 6),
                      if (_isLoadingCountries)
                        _buildLoadingBox('Loading countries...')
                      else if (_countriesError != null)
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                _countriesError!,
                                style: GoogleFonts.inter(fontSize: 12, color: Colors.redAccent),
                              ),
                            ),
                            TextButton(
                              onPressed: _loadCountries,
                              child: const Text('Retry'),
                            ),
                          ],
                        )
                      else
                        SearchableDropdownField<Country>(
                          key: ValueKey('country_${_selectedCountry?.id}_${_selectedCountry?.name}'),
                          value: _selectedCountry,
                          hintText: 'Select country...',
                          sheetTitle: 'Select Country',
                          items: _countries,
                          itemLabel: (c) => c.name,
                          onChanged: (val) {
                            setState(() {
                              _selectedCountry = val;
                              _selectedRegion = null;
                              _selectedCity = null;
                              _isProgrammaticLocationUpdate = true;
                              _regionTextController.clear();
                              _cityTextController.clear();
                              _isProgrammaticLocationUpdate = false;
                              _clearResolvedPincode();
                              if (val != null) {
                                widget.model.country = val.name;
                                widget.model.countryId = val.id > 0 ? val.id : null;
                                if (val.id > 0) {
                                  _loadRegions(val.id);
                                } else {
                                  _regions = [];
                                  _cities = [];
                                }
                              }
                            });
                            _scheduleGeocodeFromFields(immediate: true);
                          },
                          validator: (val) =>
                              val == null ? 'Please select a country' : null,
                        ),
                      const SizedBox(height: 16),

                      _buildFieldLabel('Region / State *'),
                      if (_isLoadingRegions)
                        _buildLoadingBox('Loading regions...')
                      else if (_regions.isNotEmpty)
                        SearchableDropdownField<Region>(
                          key: ValueKey('region_${_selectedCountry?.id}_${_selectedRegion?.id}_${_selectedRegion?.name}'),
                          value: _selectedRegion,
                          hintText: 'Select Region / State',
                          sheetTitle: 'Select Region / State',
                          items: _regions,
                          itemLabel: (r) => r.name,
                          onChanged: (val) {
                            setState(() {
                              _selectedRegion = val;
                              _selectedCity = null;
                              _isProgrammaticLocationUpdate = true;
                              _cityTextController.clear();
                              _isProgrammaticLocationUpdate = false;
                              _clearResolvedPincode();
                              if (val != null) {
                                _isProgrammaticLocationUpdate = true;
                                _regionTextController.text = val.name;
                                _isProgrammaticLocationUpdate = false;
                                widget.model.regionState = val.name;
                                widget.model.regionId = val.id > 0 ? val.id : null;
                                if (val.id > 0) {
                                  _loadCities(val.id);
                                } else {
                                  _cities = [];
                                }
                              } else {
                                widget.model.regionState = '';
                                widget.model.regionId = null;
                              }
                            });
                            _scheduleGeocodeFromFields(immediate: true);
                          },
                          validator: (val) =>
                              val == null && _regionTextController.text.trim().isEmpty
                                  ? 'Please select region / state'
                                  : null,
                        )
                      else
                        _buildTextField(
                          controller: _regionTextController,
                          hintText: 'Enter Region / State',
                          capitalizeWords: true,
                          validator: (v) => v == null || v.trim().isEmpty
                              ? 'Please enter region / state'
                              : null,
                        ),
                      const SizedBox(height: 16),

                      _buildFieldLabel('City *'),
                      if (_isLoadingCities)
                        _buildLoadingBox('Loading cities...')
                      else if (_cities.isNotEmpty)
                        SearchableDropdownField<City>(
                          key: ValueKey('city_${_selectedRegion?.id}_${_selectedCity?.id}_${_selectedCity?.name}'),
                          value: _selectedCity,
                          hintText: 'Select City',
                          sheetTitle: 'Select City',
                          items: _cities,
                          itemLabel: (city) => city.name,
                          onChanged: (val) {
                            setState(() {
                              _selectedCity = val;
                              _clearResolvedPincode();
                              if (val != null) {
                                _isProgrammaticLocationUpdate = true;
                                _cityTextController.text = val.name;
                                _isProgrammaticLocationUpdate = false;
                                widget.model.city = val.name;
                                widget.model.cityId = val.id > 0 ? val.id : null;
                              } else {
                                widget.model.city = '';
                                widget.model.cityId = null;
                              }
                            });
                          },
                          validator: (val) =>
                              val == null && _cityTextController.text.trim().isEmpty
                                  ? 'Please select city'
                                  : null,
                        )
                      else
                        _buildTextField(
                          controller: _cityTextController,
                          hintText: 'Enter City',
                          capitalizeWords: true,
                          validator: (v) => v == null || v.trim().isEmpty
                              ? 'Please enter city'
                              : null,
                        ),
                      const SizedBox(height: 16),

                      _buildFieldLabel('Pincode / Postal Code *'),
                      _buildTextField(
                        controller: _pincodeController,
                        hintText: 'e.g. 500001 or 10001',
                        keyboardType: TextInputType.text,
                        validator: (v) => v == null || v.trim().isEmpty
                            ? 'Please enter pincode / postal code'
                            : null,
                      ),
                      ResolvedLocationInfoBox(
                        isLoading: _isResolvingGeocode || _isDetectingLocation,
                        latitude: _resolvedLat,
                        longitude: _resolvedLng,
                        resolvedArea: _resolvedArea,
                        resolvedPincode: _resolvedPincode,
                        currentPincode: _pincodeController.text,
                        onApplyPincode: (_resolvedPincode != null &&
                                _resolvedPincode!.isNotEmpty)
                            ? () {
                                setState(() {
                                  _pincodeController.text = _resolvedPincode!;
                                  widget.model.pincode = _resolvedPincode!;
                                  _lastAutoFilledPincode = _resolvedPincode!;
                                });
                              }
                            : null,
                      ),
                      const SizedBox(height: 16),

                      _buildFieldLabel('Contact Person *'),
                      _buildTextField(
                        controller: _contactPersonController,
                        hintText: 'Full Name',
                        capitalizeWords: true,
                        validator: (v) =>
                            v == null || v.trim().isEmpty ? 'Please enter contact person' : null,
                      ),
                      const SizedBox(height: 16),

                      _buildFieldLabel('Contact Email *'),
                      _buildTextField(
                        controller: _emailController,
                        keyboardType: TextInputType.emailAddress,
                        hintText: 'contact@institution.com',
                        validator: (v) => Validators.validateEmail(
                          v,
                          fieldName: 'contact email',
                        ),
                      ),
                      const SizedBox(height: 16),

                      _buildFieldLabel('Contact Phone *'),
                      const SizedBox(height: 6),
                      CountryPhoneInputField(
                        hintText: 'Enter contact phone',
                        controller: _phoneController,
                        initialCountry: _contactPhoneCountry,
                        onCountryChanged: (c) {
                          setState(() {
                            _contactPhoneCountry = c;
                          });
                        },
                      ),
                      const SizedBox(height: 24),

                      // Category Specific Details Section
                      _buildCategorySpecificFields(),
                      const SizedBox(height: 20),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: Container(
        color: Colors.white,
        child: SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 18.0, vertical: 12.0),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(
                top: BorderSide(color: Color(0xFFE2E8F0), width: 1.0),
              ),
              boxShadow: [
                BoxShadow(
                  color: Color(0x0A000000),
                  blurRadius: 8,
                  offset: Offset(0, -3),
                ),
              ],
            ),
            child: SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                onPressed: _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryBlue,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                ),
                child: Text(
                  'Continue to Questionnaire',
                  style: GoogleFonts.inter(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFieldLabel(String label) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7.0),
      child: Text(
        label,
        style: GoogleFonts.inter(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: const Color(0xFF334155),
        ),
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String hintText,
    TextInputType keyboardType = TextInputType.text,
    String? Function(String?)? validator,
    TextInputAction textInputAction = TextInputAction.next,
    TextCapitalization? textCapitalization,
    bool capitalizeWords = false,
    List<TextInputFormatter>? inputFormatters,
  }) {
    final isEmail = keyboardType == TextInputType.emailAddress;
    final isNumber = keyboardType == TextInputType.number || keyboardType == TextInputType.phone;
    final isUrl = keyboardType == TextInputType.url;
    final shouldAutoCapitalize = !isEmail && !isNumber && !isUrl;

    final effectiveCapitalization = textCapitalization ??
        (shouldAutoCapitalize
            ? (capitalizeWords ? TextCapitalization.words : TextCapitalization.sentences)
            : TextCapitalization.none);

    final effectiveFormatters = <TextInputFormatter>[
      if (inputFormatters != null) ...inputFormatters,
      if (shouldAutoCapitalize)
        CapitalizeFirstLetterFormatter(words: capitalizeWords),
    ];

    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      textCapitalization: effectiveCapitalization,
      inputFormatters: effectiveFormatters.isNotEmpty ? effectiveFormatters : null,
      validator: validator,
      style: GoogleFonts.inter(
        fontSize: 14.0,
        fontWeight: FontWeight.w400,
        color: const Color(0xFF0F172A),
      ),
      decoration: InputDecoration(
        hintText: hintText,
        hintStyle: GoogleFonts.inter(
          color: const Color(0xFFB0BAC9), // Light gray hint
          fontSize: 13.0,
          fontWeight: FontWeight.w400,
        ),
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Color(0xFFE2E8F0), width: 1.1),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppColors.primaryBlue, width: 1.4),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Colors.redAccent, width: 1.1),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Colors.redAccent, width: 1.4),
        ),
      ),
    );
  }

  Widget _buildLoadingBox(String message) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE2E8F0), width: 1.1),
      ),
      child: Row(
        children: [
          const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: AppColors.primaryBlue,
            ),
          ),
          const SizedBox(width: 12),
          Text(
            message,
            style: GoogleFonts.inter(
              fontSize: 13,
              color: const Color(0xFF64748B),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDropdown({
    required String? value,
    required String hint,
    required List<String> items,
    required ValueChanged<String?> onChanged,
  }) {
    return DropdownButtonFormField<String>(
      initialValue: items.contains(value) ? value : null,
      hint: Text(
        hint,
        style: GoogleFonts.inter(
          color: const Color(0xFFB0BAC9), // Light gray hint
          fontSize: 13.0,
          fontWeight: FontWeight.w400,
        ),
      ),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: GoogleFonts.inter(
          color: const Color(0xFFB0BAC9), // Light gray hint
          fontSize: 13.0,
          fontWeight: FontWeight.w400,
        ),
        filled: true,
        fillColor: Colors.white,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Color(0xFFE2E8F0), width: 1.1),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppColors.primaryBlue, width: 1.4),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Colors.redAccent, width: 1.1),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Colors.redAccent, width: 1.4),
        ),
      ),
      icon: const Icon(Icons.keyboard_arrow_down_rounded,
          color: Color(0xFF64748B)),
      items: items.map((item) {
        return DropdownMenuItem<String>(
          value: item,
          child: Text(
            item,
            style: GoogleFonts.inter(
              fontSize: 14.0,
              color: const Color(0xFF0F172A),
            ),
          ),
        );
      }).toList(),
      onChanged: onChanged,
    );
  }

  Widget _buildCategorySpecificFields() {
    final dynamicFields = widget.model.categoryConfig?.detailFields ?? [];

    if (dynamicFields.isNotEmpty) {
      final groupLabel = dynamicFields.first.groupLabel;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.tune_rounded,
                size: 18,
                color: Color(0xFF64748B),
              ),
              const SizedBox(width: 8),
              Text(
                groupLabel,
                style: GoogleFonts.inter(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF0F172A),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ...dynamicFields.map((field) {
            final labelText = '${field.label}${field.isRequired ? ' *' : ''}';
            final hintText = field.placeholder ??
                (field.unit != null ? 'e.g. 100 (${field.unit})' : 'Enter ${field.label.toLowerCase()}');

            Widget inputWidget;

            if (field.inputType == 'select') {
              inputWidget = _buildDropdown(
                value: _dynamicSelects[field.fieldKey],
                hint: field.placeholder ?? 'Select...',
                items: field.options,
                onChanged: (val) {
                  setState(() {
                    _dynamicSelects[field.fieldKey] = val;
                  });
                },
              );
            } else if (field.inputType == 'number') {
              final ctrl = _dynamicControllers[field.fieldKey]!;
              inputWidget = _buildTextField(
                controller: ctrl,
                keyboardType: TextInputType.number,
                hintText: hintText,
                validator: field.isRequired
                    ? (v) => v == null || v.trim().isEmpty ? 'Please enter ${field.label.toLowerCase()}' : null
                    : null,
              );
            } else if (field.inputType == 'decimal') {
              final ctrl = _dynamicControllers[field.fieldKey]!;
              inputWidget = _buildTextField(
                controller: ctrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                hintText: hintText,
                validator: field.isRequired
                    ? (v) => v == null || v.trim().isEmpty ? 'Please enter ${field.label.toLowerCase()}' : null
                    : null,
              );
            } else {
              final ctrl = _dynamicControllers[field.fieldKey]!;
              inputWidget = _buildTextField(
                controller: ctrl,
                hintText: hintText,
                validator: field.isRequired
                    ? (v) => v == null || v.trim().isEmpty ? 'Please enter ${field.label.toLowerCase()}' : null
                    : null,
              );
            }

            return Padding(
              padding: const EdgeInsets.only(bottom: 16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildFieldLabel(labelText),
                  inputWidget,
                ],
              ),
            );
          }),
        ],
      );
    }

    return const SizedBox.shrink();
  }
}

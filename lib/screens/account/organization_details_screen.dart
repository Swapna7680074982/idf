import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../bloc/app_bloc.dart';
import '../../bloc/app_event.dart';
import '../../core/theme.dart';
import '../../core/capitalization_formatter.dart';
import '../../data/countries_data.dart';
import '../../models/meta_models.dart';
import '../../services/account_service.dart';
import '../../services/metadata_service.dart';
import '../../widgets/country_phone_input_field.dart';
import '../../core/validators.dart';

class OrganizationDetailsScreen extends StatefulWidget {
  const OrganizationDetailsScreen({super.key});

  @override
  State<OrganizationDetailsScreen> createState() =>
      _OrganizationDetailsScreenState();
}

class _OrganizationDetailsScreenState extends State<OrganizationDetailsScreen> {
  final _formKey = GlobalKey<FormState>();

  late TextEditingController _orgNameController;
  late TextEditingController _countryController;
  late TextEditingController _stateController;
  late TextEditingController _cityController;
  late TextEditingController _addressController;
  late TextEditingController _contactPersonController;
  late TextEditingController _contactEmailController;
  late TextEditingController _contactPhoneController;
  late TextEditingController _otherOrgTypeController;

  late String _selectedOrgType;
  int? _selectedOrgTypeId;
  int? _countryId;
  int? _regionId;
  int? _cityId;

  Country _contactCountry = CountryData.defaultCountry;
  bool _isLoading = true;
  bool _isSaving = false;

  bool get _isOtherOrgTypeSelected =>
      _selectedOrgType.trim().toLowerCase() == 'other';

  final List<String> _orgTypes = [
    'Institution',
    'College / University',
    'Hospital / Healthcare Facility',
    'Research Institute',
    'Non-Profit / NGO',
    'Other',
  ];
  final List<OrganizationType> _backendOrgTypesList = [];

  @override
  void initState() {
    super.initState();
    final user = context.read<AppBloc>().state.user;
    _orgNameController = TextEditingController(text: user.organizationName);
    _otherOrgTypeController = TextEditingController();
    final savedOrgType = user.organizationType.trim();
    final matchedInit = _orgTypes
        .where((t) => t.toLowerCase() == savedOrgType.toLowerCase())
        .firstOrNull;
    if (matchedInit != null) {
      _selectedOrgType = matchedInit;
    } else if (savedOrgType.isNotEmpty) {
      _selectedOrgType = 'Other';
      _otherOrgTypeController.text = savedOrgType;
    } else {
      _selectedOrgType = _orgTypes.first;
    }
    _selectedOrgTypeId = user.organizationTypeId;
    _countryId = user.countryId;
    _regionId = user.regionId;
    _cityId = user.cityId;

    _countryController = TextEditingController(text: user.country);
    _stateController = TextEditingController(
      text: user.state.isNotEmpty ? user.state : '',
    );
    _cityController = TextEditingController(
      text: user.city.isNotEmpty ? user.city : '',
    );
    _addressController = TextEditingController(
      text: user.address.isNotEmpty ? user.address : '',
    );
    _contactPersonController = TextEditingController(
      text: user.fullName.isNotEmpty ? user.fullName : '',
    );
    _contactEmailController = TextEditingController(
      text: user.contactEmail.isNotEmpty ? user.contactEmail : '',
    );
    final rawPhone = user.contactPhone;
    if (rawPhone.startsWith('+')) {
      final parts = rawPhone.split(' ');
      if (parts.length > 1) {
        _contactCountry = CountryData.findByPhoneCode(parts.first);
        _contactPhoneController = TextEditingController(text: parts.sublist(1).join('').replaceAll(RegExp(r'\D'), ''));
      } else {
        final match = kAllCountries.firstWhere(
          (c) => rawPhone.startsWith(c.phoneCode),
          orElse: () => CountryData.defaultCountry,
        );
        _contactCountry = match;
        _contactPhoneController = TextEditingController(
          text: rawPhone.substring(match.phoneCode.length).replaceAll(RegExp(r'\D'), ''),
        );
      }
    } else {
      _contactPhoneController = TextEditingController(text: rawPhone.replaceAll(RegExp(r'\D'), ''));
    }

    _fetchOrganizationDetails();
  }

  Future<void> _fetchOrganizationDetails() async {
    try {
      final org = await AccountService.getOrganizationDetails();

      String resolvedOrgName = org.name.isNotEmpty ? org.name : _orgNameController.text;
      String resolvedCountry = org.country.isNotEmpty ? org.country : _countryController.text;
      String resolvedRegion = (org.region != null && org.region!.isNotEmpty)
          ? org.region!
          : _stateController.text;
      String resolvedCity = (org.city != null && org.city!.isNotEmpty)
          ? org.city!
          : _cityController.text;
      String resolvedOrgType = org.organizationType.isNotEmpty
          ? org.organizationType
          : _selectedOrgType;

      int? effectiveOrgTypeId = org.organizationTypeId ?? _selectedOrgTypeId;
      int? effectiveCountryId = org.countryId ?? _countryId;
      int? effectiveRegionId = org.regionId ?? _regionId;
      int? effectiveCityId = org.cityId ?? _cityId;

      // 1. Fetch backend dynamic Organization Types
      try {
        final backendOrgTypes = await MetadataService.getOrganizationTypes();
        _backendOrgTypesList.clear();
        _backendOrgTypesList.addAll(backendOrgTypes);

        for (final t in backendOrgTypes) {
          if (!_orgTypes.any((existing) => existing.toLowerCase() == t.name.toLowerCase())) {
            _orgTypes.add(t.name);
          }
        }
        _orgTypes.removeWhere((t) => t.trim().toLowerCase() == 'other');
        _orgTypes.add('Other');
        if (effectiveOrgTypeId != null) {
          final matched = backendOrgTypes.where((t) => t.id == effectiveOrgTypeId).firstOrNull;
          if (matched != null) {
            resolvedOrgType = matched.name;
          }
        } else if (resolvedOrgType.isNotEmpty) {
          final matched = backendOrgTypes.where((t) => t.name.toLowerCase() == resolvedOrgType.toLowerCase()).firstOrNull;
          if (matched != null) {
            effectiveOrgTypeId = matched.id;
          }
        }
      } catch (_) {}

      // 2. Resolve Country Name / ID
      if (effectiveCountryId != null && resolvedCountry.isEmpty) {
        try {
          final countries = await MetadataService.getCountries();
          final matched = countries.where((c) => c.id == effectiveCountryId).firstOrNull;
          if (matched != null) {
            resolvedCountry = matched.name;
          }
        } catch (_) {}
      } else if (resolvedCountry.isNotEmpty && effectiveCountryId == null) {
        try {
          final countries = await MetadataService.getCountries();
          final matched = countries.where((c) => c.name.toLowerCase() == resolvedCountry.toLowerCase()).firstOrNull;
          if (matched != null) {
            effectiveCountryId = matched.id;
          }
        } catch (_) {}
      }

      // 3. Resolve Region/State Name from region_id if region string is missing
      if (resolvedRegion.isEmpty && effectiveRegionId != null) {
        try {
          final regions = await MetadataService.getRegions(effectiveCountryId ?? 1);
          final matched = regions.where((r) => r.id == effectiveRegionId).firstOrNull;
          if (matched != null) {
            resolvedRegion = matched.name;
          }
        } catch (_) {}
      }

      // 4. Resolve City Name from city_id if city string is missing
      if (resolvedCity.isEmpty && effectiveRegionId != null && effectiveCityId != null) {
        try {
          final cities = await MetadataService.getCities(effectiveRegionId);
          final matched = cities.where((c) => c.id == effectiveCityId).firstOrNull;
          if (matched != null) {
            resolvedCity = matched.name;
          }
        } catch (_) {}
      }

      if (mounted) {
        setState(() {
          _selectedOrgTypeId = effectiveOrgTypeId;
          _countryId = effectiveCountryId;
          _regionId = effectiveRegionId;
          _cityId = effectiveCityId;

          if (resolvedOrgName.isNotEmpty) _orgNameController.text = resolvedOrgName;
          if (resolvedCountry.isNotEmpty) _countryController.text = resolvedCountry;
          if (resolvedRegion.isNotEmpty) _stateController.text = resolvedRegion;
          if (resolvedCity.isNotEmpty) _cityController.text = resolvedCity;
          if (org.address.isNotEmpty) _addressController.text = org.address;
          if (org.contactPerson.isNotEmpty) _contactPersonController.text = org.contactPerson;
          if (org.contactEmail.isNotEmpty) _contactEmailController.text = org.contactEmail;
          if (org.contactPhone.isNotEmpty) {
            final raw = org.contactPhone.trim();
            if (raw.startsWith('+')) {
              final parts = raw.split(' ');
              if (parts.length > 1) {
                _contactCountry = CountryData.findByPhoneCode(parts.first);
                _contactPhoneController.text = parts.sublist(1).join('').replaceAll(RegExp(r'\D'), '');
              } else {
                final match = kAllCountries.firstWhere(
                  (c) => raw.startsWith(c.phoneCode),
                  orElse: () => CountryData.defaultCountry,
                );
                _contactCountry = match;
                _contactPhoneController.text = raw.substring(match.phoneCode.length).replaceAll(RegExp(r'\D'), '');
              }
            } else {
              _contactPhoneController.text = raw.replaceAll(RegExp(r'\D'), '');
            }
          }

          if (resolvedOrgType.isNotEmpty) {
            final exactMatch = _orgTypes
                .where((t) => t.toLowerCase() == resolvedOrgType.toLowerCase())
                .firstOrNull;
            if (exactMatch != null) {
              _selectedOrgType = exactMatch;
            } else {
              _selectedOrgType = 'Other';
              _otherOrgTypeController.text = resolvedOrgType;
            }
          }
          _isLoading = false;
        });

        final syncedOrgType = _isOtherOrgTypeSelected &&
                _otherOrgTypeController.text.trim().isNotEmpty
            ? _otherOrgTypeController.text.trim()
            : _selectedOrgType;

        // Also synchronize AppBloc user state so cached state/city are updated
        context.read<AppBloc>().add(
          UpdateUserProfileRequested(
            organizationName: resolvedOrgName,
            organizationType: syncedOrgType,
            country: resolvedCountry,
            state: resolvedRegion,
            city: resolvedCity,
            address: org.address.isNotEmpty ? org.address : _addressController.text,
            contactEmail: org.contactEmail.isNotEmpty ? org.contactEmail : _contactEmailController.text,
            contactPhone: org.contactPhone.isNotEmpty ? org.contactPhone : _contactPhoneController.text,
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _orgNameController.dispose();
    _countryController.dispose();
    _stateController.dispose();
    _cityController.dispose();
    _addressController.dispose();
    _contactPersonController.dispose();
    _contactEmailController.dispose();
    _contactPhoneController.dispose();
    _otherOrgTypeController.dispose();
    super.dispose();
  }

  Future<void> _saveChanges() async {
    if (_formKey.currentState?.validate() ?? false) {
      setState(() {
        _isSaving = true;
      });

      final orgName = _orgNameController.text.trim();
      final address = _addressController.text.trim();
      final contactPerson = _contactPersonController.text.trim();
      final contactEmail = _contactEmailController.text.trim();
      final contactPhoneDigits = _contactPhoneController.text.trim();
      final fullContactPhone = contactPhoneDigits.isNotEmpty
          ? '${_contactCountry.phoneCode} $contactPhoneDigits'
          : null;

      // Resolve orgTypeId if null
      int? orgTypeId = _selectedOrgTypeId;
      if (orgTypeId == null && _backendOrgTypesList.isNotEmpty) {
        final match = _backendOrgTypesList
            .where((t) => t.name.toLowerCase() == _selectedOrgType.toLowerCase())
            .firstOrNull;
        if (match != null) {
          orgTypeId = match.id;
        }
      }
      final effectiveOrgType = _isOtherOrgTypeSelected
          ? _otherOrgTypeController.text.trim()
          : _selectedOrgType;

      try {
        await AccountService.updateOrganizationDetails(
          name: orgName.isNotEmpty ? orgName : null,
          address: address.isNotEmpty ? address : null,
          contactPerson: contactPerson.isNotEmpty ? contactPerson : null,
          contactEmail: contactEmail.isNotEmpty ? contactEmail : null,
          contactPhone: fullContactPhone,
          organizationTypeId: orgTypeId,
          organizationType: effectiveOrgType,
          countryId: _countryId,
          regionId: _regionId,
          cityId: _cityId,
        );

        if (mounted) {
          context.read<AppBloc>().add(
                UpdateUserProfileRequested(
                  organizationName: orgName,
                  organizationType: effectiveOrgType,
                  country: _countryController.text.trim(),
                  state: _stateController.text.trim(),
                  city: _cityController.text.trim(),
                  address: address,
                  contactEmail: contactEmail,
                  contactPhone: fullContactPhone ?? '',
                ),
              );

          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Organization details updated successfully',
                style: GoogleFonts.inter(fontWeight: FontWeight.w500),
              ),
              backgroundColor: AppColors.success,
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
          );

          Navigator.of(context).pop(true);
        }
      } catch (e) {
        if (mounted) {
          setState(() {
            _isSaving = false;
          });
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Failed to update organization details: $e',
                style: GoogleFonts.inter(fontWeight: FontWeight.w500),
              ),
              backgroundColor: Colors.redAccent,
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: Color(0xFF0F172A)),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          'Organization Details',
          style: GoogleFonts.inter(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF0F172A),
          ),
        ),
      ),
      body: SafeArea(
        child: _isLoading
            ? const Center(
                child: CircularProgressIndicator(color: AppColors.primaryBlue),
              )
            : Column(
                children: [
                  Expanded(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 12.0),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 8),

                      // Organization Name
                      _buildFieldLabel('Organization / Institution Name'),
                      const SizedBox(height: 8),
                      _buildTextField(
                        controller: _orgNameController,
                        hintText: 'Organization / Institution Name',
                        capitalizeWords: true,
                        textInputAction: TextInputAction.next,
                        validator: (val) => val == null || val.trim().isEmpty
                            ? 'Please enter organization name'
                            : null,
                      ),
                      const SizedBox(height: 20),

                      // Organization Type (Dropdown)
                      _buildFieldLabel('Organization Type'),
                      const SizedBox(height: 8),
                      _buildDropdown(),
                      if (_isOtherOrgTypeSelected) ...[
                        const SizedBox(height: 16),
                        _buildFieldLabel('Specify Organization Type'),
                        const SizedBox(height: 8),
                        _buildTextField(
                          controller: _otherOrgTypeController,
                          hintText: 'Enter type of organization',
                          capitalizeWords: true,
                          textInputAction: TextInputAction.next,
                          validator: (val) {
                            if (!_isOtherOrgTypeSelected) return null;
                            return (val == null || val.trim().isEmpty)
                                ? 'Please specify organization type'
                                : null;
                          },
                        ),
                      ],
                      const SizedBox(height: 20),

                      // Country
                      _buildFieldLabel('Country'),
                      const SizedBox(height: 8),
                      _buildTextField(
                        controller: _countryController,
                        hintText: 'Country',
                        capitalizeWords: true,
                        textInputAction: TextInputAction.next,
                        validator: (val) => val == null || val.trim().isEmpty
                            ? 'Please enter country'
                            : null,
                      ),
                      const SizedBox(height: 20),

                      // Region / State
                      _buildFieldLabel('Region / State'),
                      const SizedBox(height: 8),
                      _buildTextField(
                        controller: _stateController,
                        hintText: 'Region / State',
                        capitalizeWords: true,
                        textInputAction: TextInputAction.next,
                      ),
                      const SizedBox(height: 20),

                      // City
                      _buildFieldLabel('City'),
                      const SizedBox(height: 8),
                      _buildTextField(
                        controller: _cityController,
                        hintText: 'City',
                        capitalizeWords: true,
                        textInputAction: TextInputAction.next,
                      ),
                      const SizedBox(height: 20),

                      // Address
                      _buildFieldLabel('Address'),
                      const SizedBox(height: 8),
                      _buildTextField(
                        controller: _addressController,
                        hintText: 'Street address',
                        textInputAction: TextInputAction.next,
                      ),
                      const SizedBox(height: 20),

                      // Contact Person
                      _buildFieldLabel('Contact Person'),
                      const SizedBox(height: 8),
                      _buildTextField(
                        controller: _contactPersonController,
                        hintText: 'Full name of contact person',
                        capitalizeWords: true,
                        textInputAction: TextInputAction.next,
                      ),
                      const SizedBox(height: 20),

                      // Contact Email
                      _buildFieldLabel('Contact Email'),
                      const SizedBox(height: 8),
                      _buildTextField(
                        controller: _contactEmailController,
                        hintText: 'contact@org.com',
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        validator: (val) => Validators.validateEmail(
                          val,
                          isRequired: false,
                          fieldName: 'contact email',
                        ),
                      ),
                      const SizedBox(height: 20),

                      // Contact Phone
                      _buildFieldLabel('Contact Phone'),
                      const SizedBox(height: 8),
                      CountryPhoneInputField(
                        hintText: 'Enter contact phone',
                        controller: _contactPhoneController,
                        initialCountry: _contactCountry,
                        isRequired: false,
                        textInputAction: TextInputAction.done,
                        onCountryChanged: (c) {
                          setState(() {
                            _contactCountry = c;
                          });
                        },
                      ),
                      const SizedBox(height: 32),
                    ],
                  ),
                ),
              ),
            ),

            // Sticky Save Changes Button
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
              child: SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: _isSaving ? null : _saveChanges,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryBlue,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(26),
                    ),
                  ),
                  child: _isSaving
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          'Save Changes',
                          style: GoogleFonts.inter(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFieldLabel(String label) {
    return Text(
      label,
      style: GoogleFonts.inter(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        color: const Color(0xFF334155),
      ),
    );
  }

  Widget _buildDropdown() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE2E8F0), width: 1.2),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: _selectedOrgType,
          isExpanded: true,
          icon: const Icon(Icons.keyboard_arrow_down, color: Color(0xFF64748B)),
          style: GoogleFonts.inter(
            fontSize: 15,
            fontWeight: FontWeight.w400,
            color: const Color(0xFF0F172A),
          ),
          items: _orgTypes.map((String type) {
            return DropdownMenuItem<String>(
              value: type,
              child: Text(type),
            );
          }).toList(),
          onChanged: (String? newValue) {
            if (newValue != null) {
              setState(() {
                _selectedOrgType = newValue;
                final match = _backendOrgTypesList
                    .where((t) => t.name.toLowerCase() == newValue.toLowerCase())
                    .firstOrNull;
                if (match != null) {
                  _selectedOrgTypeId = match.id;
                }
              });
            }
          },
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
          fontSize: 13.0,
          color: const Color(0xFFB0BAC9),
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
          borderSide: const BorderSide(color: AppColors.primaryBlue, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Colors.redAccent, width: 1.2),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Colors.redAccent, width: 1.5),
        ),
      ),
    );
  }
}

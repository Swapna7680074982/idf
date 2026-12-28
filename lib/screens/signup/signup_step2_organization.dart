import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/theme.dart';
import '../../models/meta_models.dart';
import '../../services/api_client.dart';
import '../../services/auth_service.dart';
import '../../services/metadata_service.dart';
import '../../widgets/auth_header.dart';
import '../../widgets/custom_button.dart';
import '../../widgets/custom_text_field.dart';
import '../../widgets/meta_location_fields.dart';
import '../../widgets/searchable_selection_sheet.dart';
import 'signup_step3_verify.dart';

import '../../data/countries_data.dart';
import '../../core/validators.dart';

class SignUpStep2Screen extends StatefulWidget {
  final String fullName;
  final String email;
  final String phone;
  final String phoneCountryCode;
  final String password;
  final String confirmPassword;

  const SignUpStep2Screen({
    super.key,
    this.fullName = '',
    this.email = '',
    this.phone = '',
    this.phoneCountryCode = '+91',
    this.password = '',
    this.confirmPassword = '',
  });

  @override
  State<SignUpStep2Screen> createState() => _SignUpStep2ScreenState();
}

class _SignUpStep2ScreenState extends State<SignUpStep2Screen> {
  final _orgNameController = TextEditingController();
  final _addressController = TextEditingController();
  final _contactPersonController = TextEditingController();
  final _contactEmailController = TextEditingController();
  final _contactPhoneController = TextEditingController();
  final _otherOrgTypeController = TextEditingController();

  bool get _isOtherOrgTypeSelected =>
      (_selectedOrgType?.name.trim().toLowerCase() ?? '') == 'other';

  List<OrganizationType> _orgTypes = [];
  OrganizationType? _selectedOrgType;
  MetaLocationValue _locationValue = const MetaLocationValue();

  bool _isLoading = false;
  bool _isLoadingMetadata = true;

  Country? _selectedContactCountry;
  bool _userPickedContactCountry = false;

  @override
  void initState() {
    super.initState();
    _selectedContactCountry = CountryData.findByPhoneCode(widget.phoneCountryCode);
    _contactPersonController.text = widget.fullName;
    _contactEmailController.text = widget.email;
    _contactPhoneController.text = widget.phone;
    _loadInitialMetadata();
  }

  Future<void> _loadInitialMetadata() async {
    try {
      final types = await MetadataService.getOrganizationTypes();
      await CountryData.fetchDynamicCountries();

      if (mounted) {
        final typesList = List<OrganizationType>.from(types);
        if (!typesList.any((t) => t.name.trim().toLowerCase() == 'other')) {
          typesList.add(const OrganizationType(id: -1, name: 'Other'));
        }
        setState(() {
          _orgTypes = typesList;
          if (_orgTypes.isNotEmpty) _selectedOrgType = _orgTypes.first;
          _isLoadingMetadata = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoadingMetadata = false;
        });
      }
    }
  }

  int? _resolveCountryId(String countryName, String countryCode) {
    final countries = CountryData.currentCountries;
    final cleanCode = countryCode.trim().toUpperCase();
    if (cleanCode.isNotEmpty) {
      final byCode = countries
          .where((c) => c.id > 0 && c.isoCode.trim().toUpperCase() == cleanCode)
          .firstOrNull;
      if (byCode != null) return byCode.id;
    }

    final cleanName = countryName.trim().toLowerCase();
    if (cleanName.isNotEmpty) {
      final byName = countries
          .where((c) => c.id > 0 && c.name.trim().toLowerCase() == cleanName)
          .firstOrNull;
      if (byName != null) return byName.id;
    }

    return null;
  }

  @override
  void dispose() {
    _orgNameController.dispose();
    _addressController.dispose();
    _contactPersonController.dispose();
    _contactEmailController.dispose();
    _contactPhoneController.dispose();
    _otherOrgTypeController.dispose();
    super.dispose();
  }

  void _onContinue() async {
    final orgName = _orgNameController.text.trim();
    if (orgName.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter your organization name'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    if (_selectedOrgType == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select an organization type'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    if (_isOtherOrgTypeSelected && _otherOrgTypeController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please specify the type of organization'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    final effectiveOrgType = _isOtherOrgTypeSelected
        ? _otherOrgTypeController.text.trim()
        : (_selectedOrgType?.name ?? '');

    if (_locationValue.country.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select a country'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    final contactEmail = _contactEmailController.text.trim();
    if (contactEmail.isNotEmpty) {
      final contactEmailError = Validators.validateEmail(
        contactEmail,
        isRequired: false,
        fieldName: 'contact email',
      );
      if (contactEmailError != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(contactEmailError),
            backgroundColor: Colors.redAccent,
          ),
        );
        return;
      }
    }

    final contactPhone = _contactPhoneController.text.trim();
    final contactPhoneError = CountryData.validatePhoneNumber(
      country: _selectedContactCountry,
      phoneNumber: contactPhone,
      isRequired: false,
      fieldName: 'contact phone',
    );
    if (contactPhoneError != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(contactPhoneError),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    final chosenCountry = _locationValue.country.trim();
    final chosenCountryCode = _locationValue.countryCode.trim();
    final chosenState = _locationValue.region.trim();
    final chosenCity = _locationValue.city.trim();
    final chosenArea = _locationValue.area.trim();
    final chosenPincode = _locationValue.pincode.trim();

    if (chosenCity.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select or enter your city'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      int? countryId = _resolveCountryId(chosenCountry, chosenCountryCode);
      if (countryId == null) {
        await CountryData.fetchDynamicCountries();
        countryId = _resolveCountryId(chosenCountry, chosenCountryCode);
      }

      if (countryId == null) {
        if (mounted) {
          setState(() {
            _isLoading = false;
          });
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Please select a valid country from the list'),
              backgroundColor: Colors.redAccent,
            ),
          );
        }
        return;
      }

      // API call: POST /api/auth/register/start
      final registerStartResult = await AuthService.registerStart(
        fullName: widget.fullName,
        email: widget.email,
        phoneCountryCode: widget.phoneCountryCode.isNotEmpty
            ? widget.phoneCountryCode
            : (_selectedContactCountry?.phoneCode ?? '+91'),
        phoneNumber: widget.phone,
        password: widget.password,
        confirmPassword: widget.confirmPassword.isNotEmpty
            ? widget.confirmPassword
            : widget.password,
        organizationName: orgName,
        organizationTypeId:
            (_selectedOrgType != null && _selectedOrgType!.id > 0)
                ? _selectedOrgType!.id
                : null,
        organizationType: effectiveOrgType,
        countryId: countryId,
        country: chosenCountry,
        countryCode: chosenCountryCode,
        state: chosenState,
        city: chosenCity,
        area: chosenArea,
        pincode: chosenPincode,
        address: _addressController.text.trim(),
        contactPerson: _contactPersonController.text.trim().isNotEmpty
            ? _contactPersonController.text.trim()
            : widget.fullName,
        contactEmail: _contactEmailController.text.trim().isNotEmpty
            ? _contactEmailController.text.trim()
            : widget.email,
        contactPhoneCode: _selectedContactCountry?.phoneCode ??
            widget.phoneCountryCode,
        contactPhone: contactPhone.isNotEmpty ? contactPhone : widget.phone,
      );

      if (mounted) {
        setState(() {
          _isLoading = false;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Verification code sent to ${registerStartResult.email}',
            ),
            backgroundColor: const Color(0xFF0284C7),
          ),
        );

        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => SignUpStep3Screen(
              fullName: widget.fullName,
              email: widget.email,
              phone: widget.phone,
              password: widget.password,
              organizationName: orgName,
              organizationType: effectiveOrgType,
              country: chosenCountry,
              state: chosenState,
              city: chosenCity,
              address: _addressController.text.trim(),
              codeLength: registerStartResult.verification.codeLength,
            ),
          ),
        );
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.message),
            backgroundColor: Colors.redAccent,
            duration: const Duration(seconds: 4),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Registration error: ${e.toString()}'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SingleChildScrollView(
        child: Column(
          children: [
            // Top Header
            const AuthHeader(
              title: 'Organization Details',
              subtitle: 'Tell us about your organization',
              currentStep: 2,
              totalSteps: 4,
            ),

            // Form Content
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 24.0),
              child: _isLoadingMetadata
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(40.0),
                        child: CircularProgressIndicator(),
                      ),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                  CustomTextField(
                    label: 'Organization / Institution Name',
                    hintText: 'World Health Centre',
                    controller: _orgNameController,
                    capitalizeWords: true,
                    textInputAction: TextInputAction.next,
                  ),
                  const SizedBox(height: 16),

                  // Organization Type
                  SearchableDropdownField<OrganizationType>(
                    label: 'Organization Type',
                    value: _selectedOrgType,
                    hintText: 'Select type...',
                    sheetTitle: 'Select Organization Type',
                    items: _orgTypes,
                    itemLabel: (type) => type.name,
                    onChanged: (val) {
                      setState(() {
                        _selectedOrgType = val;
                      });
                    },
                  ),
                  if (_isOtherOrgTypeSelected) ...[
                    const SizedBox(height: 16),
                    CustomTextField(
                      label: 'Specify Organization Type',
                      hintText: 'Enter your organization type',
                      controller: _otherOrgTypeController,
                      capitalizeWords: true,
                      textInputAction: TextInputAction.next,
                    ),
                  ],
                  const SizedBox(height: 16),

                  // Country -> State / Region -> City -> Area / Building -> Pincode
                  MetaLocationSection(
                    initialCountry: _locationValue.country,
                    initialCountryCode: _locationValue.countryCode,
                    initialRegion: _locationValue.region,
                    initialCity: _locationValue.city,
                    initialArea: _locationValue.area,
                    initialPincode: _locationValue.pincode,
                    requireRegion: false,
                    requireCity: true,
                    requireArea: false,
                    requirePincode: false,
                    onChanged: (val) {
                      _locationValue = val;
                      if (!_userPickedContactCountry &&
                          val.countryCode.isNotEmpty) {
                        final matched = kAllCountries
                            .where((c) =>
                                c.isoCode.toUpperCase() ==
                                val.countryCode.toUpperCase())
                            .firstOrNull;
                        if (matched != null &&
                            matched != _selectedContactCountry) {
                          setState(() {
                            _selectedContactCountry = matched;
                          });
                        }
                      }
                    },
                  ),
                  const SizedBox(height: 16),

                  CustomTextField(
                    label: 'Address',
                    hintText: 'Street address',
                    controller: _addressController,
                    textInputAction: TextInputAction.next,
                  ),
                  const SizedBox(height: 16),

                  CustomTextField(
                    label: 'Contact Person',
                    hintText: 'Full name',
                    controller: _contactPersonController,
                    capitalizeWords: true,
                    textInputAction: TextInputAction.next,
                  ),
                  const SizedBox(height: 16),

                  CustomTextField(
                    label: 'Contact Email',
                    hintText: 'contact@org.com',
                    keyboardType: TextInputType.emailAddress,
                    controller: _contactEmailController,
                    textInputAction: TextInputAction.next,
                  ),
                  const SizedBox(height: 16),

                  CountryPhoneInputField(
                    label: 'Contact Phone',
                    hintText: 'Enter contact phone',
                    controller: _contactPhoneController,
                    initialCountry: _selectedContactCountry,
                    textInputAction: TextInputAction.done,
                    onCountryChanged: (c) {
                      setState(() {
                        _userPickedContactCountry = true;
                        _selectedContactCountry = c;
                      });
                    },
                  ),
                  const SizedBox(height: 28),

                  // Continue Button
                  PrimaryButton(
                    text: 'Continue',
                    isLoading: _isLoading,
                    onPressed: _onContinue,
                  ),
                  const SizedBox(height: 56),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

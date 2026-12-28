import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/theme.dart';
import '../../../core/capitalization_formatter.dart';
import '../../../data/countries_data.dart';
import '../../../models/certification_model.dart';
import '../../../models/meta_models.dart';
import '../../../widgets/country_phone_input_field.dart';
import '../../../widgets/meta_location_fields.dart';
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

  final Map<String, TextEditingController> _dynamicControllers = {};
  final Map<String, String?> _dynamicSelects = {};

  Country _contactPhoneCountry = CountryData.defaultCountry;
  late MetaLocationValue _locationValue;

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
    _locationValue = MetaLocationValue(
      country: widget.model.country,
      countryCode: widget.model.countryCode,
      region: widget.model.regionState,
      city: widget.model.city,
      area: widget.model.area,
      pincode: widget.model.pincode,
    );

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

  @override
  void dispose() {
    _nameController.dispose();
    _addressController.dispose();
    _contactPersonController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    for (final ctrl in _dynamicControllers.values) {
      ctrl.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (_locationValue.country.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select a country'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    if (_locationValue.region.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select or enter region / state'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    if (_locationValue.city.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select or enter city'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    if (_locationValue.pincode.trim().isEmpty) {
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
      widget.model.country = _locationValue.country.trim();
      widget.model.countryCode = _locationValue.countryCode.trim();
      widget.model.countryId = null;
      widget.model.regionState = _locationValue.region.trim();
      widget.model.regionId = null;
      widget.model.city = _locationValue.city.trim();
      widget.model.cityId = null;
      widget.model.area = _locationValue.area.trim();
      widget.model.pincode = _locationValue.pincode.trim();
      widget.model.latitude = null;
      widget.model.longitude = null;
      widget.model.contactPerson = _contactPersonController.text.trim();
      final phoneDigits = _phoneController.text.trim();
      widget.model.contactPhone = phoneDigits.isNotEmpty
          ? '${_contactPhoneCountry.phoneCode} $phoneDigits'
          : '';
      widget.model.contactEmail = _emailController.text.trim();

      // Save dynamic fields
      final dynamicFields = widget.model.categoryConfig?.detailFields ?? [];
      for (final field in dynamicFields) {
        if (!_isDetailFieldVisible(field, dynamicFields)) {
          widget.model.detailFieldValues.remove(field.fieldKey);
          continue;
        }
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

                      _buildFieldLabel('Address *'),
                      _buildTextField(
                        controller: _addressController,
                        hintText: 'Building, street address',
                        validator: (v) =>
                            v == null || v.trim().isEmpty ? 'Please enter address' : null,
                      ),
                      const SizedBox(height: 16),

                      MetaLocationSection(
                        initialCountry: widget.model.country,
                        initialCountryCode: widget.model.countryCode,
                        initialRegion: widget.model.regionState,
                        initialCity: widget.model.city,
                        initialArea: widget.model.area,
                        initialPincode: widget.model.pincode,
                        requireRegion: true,
                        requireCity: true,
                        requireArea: false,
                        requirePincode: true,
                        onChanged: (val) {
                          _locationValue = val;
                          widget.model.country = val.country;
                          widget.model.countryCode = val.countryCode;
                          widget.model.regionState = val.region;
                          widget.model.city = val.city;
                          widget.model.area = val.area;
                          widget.model.pincode = val.pincode;
                        },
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

  bool _isPlaygroundAreaField(CertificationDetailField field) {
    final key = field.fieldKey.toLowerCase();
    final label = field.label.toLowerCase();
    return (key.contains('playground') && key.contains('area')) ||
        (label.contains('playground') && label.contains('area'));
  }

  bool _isDedicatedPlaygroundField(CertificationDetailField field) {
    final key = field.fieldKey.toLowerCase();
    final label = field.label.toLowerCase();
    return (key.contains('dedicated') && key.contains('playground')) ||
        (label.contains('dedicated') && label.contains('playground'));
  }

  bool _isDetailFieldVisible(
    CertificationDetailField field,
    List<CertificationDetailField> allFields,
  ) {
    if (_isPlaygroundAreaField(field)) {
      final controllerField = allFields
          .where(_isDedicatedPlaygroundField)
          .firstOrNull;
      if (controllerField != null) {
        final selected = _dynamicSelects[controllerField.fieldKey]
            ?.trim()
            .toLowerCase();
        if (selected == 'no') {
          return false;
        }
      }
    }
    return true;
  }

  Widget _buildCategorySpecificFields() {
    final dynamicFields = widget.model.categoryConfig?.detailFields ?? [];

    if (dynamicFields.isNotEmpty) {
      final groupLabel = dynamicFields.first.groupLabel;
      final visibleFields = dynamicFields
          .where((f) => _isDetailFieldVisible(f, dynamicFields))
          .toList();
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
          ...visibleFields.map((field) {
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
                    if (_isDedicatedPlaygroundField(field) &&
                        val?.trim().toLowerCase() == 'no') {
                      for (final df in dynamicFields) {
                        if (_isPlaygroundAreaField(df)) {
                          _dynamicControllers[df.fieldKey]?.clear();
                        }
                      }
                    }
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

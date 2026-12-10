import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/theme.dart';
import '../../../../core/capitalization_formatter.dart';
import '../../../../data/countries_data.dart';
import '../../../../models/meta_models.dart';
import '../../../../models/program_submission_model.dart';
import '../../../../services/metadata_service.dart';
import '../../../../widgets/country_phone_input_field.dart';
import '../../../../widgets/custom_button.dart';
import '../../../../core/validators.dart';

class Step2Organizer extends StatefulWidget {
  final ProgramSubmissionModel model;
  final VoidCallback onContinue;

  const Step2Organizer({
    super.key,
    required this.model,
    required this.onContinue,
  });

  @override
  State<Step2Organizer> createState() => _Step2OrganizerState();
}

class _Step2OrganizerState extends State<Step2Organizer> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _entityNameController;
  late TextEditingController _contactPersonController;
  late TextEditingController _phoneController;
  late TextEditingController _emailController;
  late TextEditingController _otherOrgTypeController;

  List<OrganizationType> _orgTypes = [];
  OrganizationType? _selectedOrgType;
  bool _isLoadingTypes = true;
  String? _typesError;

  Country _selectedCountry = CountryData.defaultCountry;

  bool get _isOtherOrgTypeSelected =>
      (_selectedOrgType?.name.trim().toLowerCase() ?? '') == 'other';

  @override
  void initState() {
    super.initState();
    _entityNameController = TextEditingController(text: widget.model.organizingEntityName);
    _contactPersonController = TextEditingController(text: widget.model.contactPerson);
    _otherOrgTypeController = TextEditingController();
    
    final rawPhone = widget.model.phone.trim();
    if (rawPhone.startsWith('+')) {
      final parts = rawPhone.split(' ');
      if (parts.length > 1) {
        _selectedCountry = CountryData.findByPhoneCode(parts.first);
        _phoneController = TextEditingController(text: parts.sublist(1).join('').replaceAll(RegExp(r'\D'), ''));
      } else {
        final match = kAllCountries.firstWhere(
          (c) => rawPhone.startsWith(c.phoneCode),
          orElse: () => CountryData.defaultCountry,
        );
        _selectedCountry = match;
        _phoneController = TextEditingController(
          text: rawPhone.substring(match.phoneCode.length).replaceAll(RegExp(r'\D'), ''),
        );
      }
    } else {
      _phoneController = TextEditingController(text: rawPhone.replaceAll(RegExp(r'\D'), ''));
    }

    _emailController = TextEditingController(text: widget.model.email);
    _loadOrgTypes();
  }

  Future<void> _loadOrgTypes() async {
    setState(() {
      _isLoadingTypes = true;
      _typesError = null;
    });

    try {
      final types = await MetadataService.getOrganizationTypes();
      final list = List<OrganizationType>.from(types);
      if (!list.any((t) => t.name.trim().toLowerCase() == 'other')) {
        list.add(const OrganizationType(id: -1, name: 'Other'));
      }
      if (mounted) {
        setState(() {
          _orgTypes = list;
          _isLoadingTypes = false;

          // Match by organization_type_id only if user had previously chosen one
          if (widget.model.organizationTypeId != null) {
            final matches = _orgTypes.where((t) => t.id == widget.model.organizationTypeId);
            if (matches.isNotEmpty) {
              _selectedOrgType = matches.first;
              if (_isOtherOrgTypeSelected &&
                  widget.model.organizationType.trim().isNotEmpty &&
                  widget.model.organizationType.trim().toLowerCase() != 'other') {
                _otherOrgTypeController.text = widget.model.organizationType.trim();
              }
            }
          } else if (widget.model.organizationType.isNotEmpty) {
            final matches = _orgTypes.where(
              (t) => t.name.toLowerCase() == widget.model.organizationType.toLowerCase(),
            );
            if (matches.isNotEmpty) {
              _selectedOrgType = matches.first;
            } else {
              final otherItem = _orgTypes
                  .where((t) => t.name.trim().toLowerCase() == 'other')
                  .firstOrNull;
              if (otherItem != null) {
                _selectedOrgType = otherItem;
                _otherOrgTypeController.text = widget.model.organizationType.trim();
              }
            }
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoadingTypes = false;
          _typesError = 'Failed to load organization types: ${e.toString()}';
        });
      }
    }
  }

  @override
  void dispose() {
    _entityNameController.dispose();
    _contactPersonController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _otherOrgTypeController.dispose();
    super.dispose();
  }

  void _handleContinue() {
    if (_formKey.currentState?.validate() ?? false) {
      widget.model.organizingEntityName = _entityNameController.text.trim();
      final effectiveOrgType = _isOtherOrgTypeSelected
          ? _otherOrgTypeController.text.trim()
          : (_selectedOrgType?.name ?? '');
      widget.model.organizationType = effectiveOrgType;
      widget.model.organizationTypeId =
          (_selectedOrgType != null && _selectedOrgType!.id > 0)
              ? _selectedOrgType!.id
              : null;
      widget.model.contactPerson = _contactPersonController.text.trim();
      final phoneDigits = _phoneController.text.trim();
      widget.model.phone = phoneDigits.isNotEmpty ? '${_selectedCountry.phoneCode} $phoneDigits' : '';
      widget.model.email = _emailController.text.trim();
      widget.onContinue();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter all required organizer fields'),
          backgroundColor: Color(0xFFEF4444),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Organizing Entity Name
          _buildFieldLabel('Organizing Entity Name *'),
          const SizedBox(height: 6),
          TextFormField(
            controller: _entityNameController,
            textInputAction: TextInputAction.next,
            textCapitalization: TextCapitalization.words,
            inputFormatters: const [CapitalizeFirstLetterFormatter(words: true)],
            decoration: const InputDecoration(
              hintText: 'e.g. World Health Centre / University Campus',
            ),
            validator: (val) =>
                val == null || val.trim().isEmpty ? 'Please enter entity name' : null,
          ),
          const SizedBox(height: 16),

          // Organization Type (Backend API)
          _buildFieldLabel('Organization Type *'),
          const SizedBox(height: 6),
          if (_isLoadingTypes)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Row(
                children: [
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primaryBlue),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    'Loading organization types from server...',
                    style: GoogleFonts.inter(fontSize: 13.5, color: const Color(0xFF64748B)),
                  ),
                ],
              ),
            )
          else if (_typesError != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFFECACA)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.error_outline_rounded, color: Color(0xFFDC2626), size: 18),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _typesError!,
                      style: GoogleFonts.inter(fontSize: 12.5, color: const Color(0xFFB91C1C)),
                    ),
                  ),
                  TextButton(
                    onPressed: _loadOrgTypes,
                    child: const Text('Retry'),
                  ),
                ],
              ),
            )
          else
            DropdownButtonFormField<OrganizationType>(
              initialValue: _selectedOrgType,
              hint: Text(
                'Select organization type',
                style: GoogleFonts.inter(fontSize: 13.5, color: const Color(0xFF94A3B8)),
              ),
              decoration: const InputDecoration(
                contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              ),
              icon: const Icon(Icons.keyboard_arrow_down_rounded, color: Color(0xFF64748B)),
              items: _orgTypes.map((type) {
                return DropdownMenuItem<OrganizationType>(
                  value: type,
                  child: Text(
                    type.name,
                    style: GoogleFonts.inter(fontSize: 13.5, color: AppColors.textPrimary),
                  ),
                );
              }).toList(),
              onChanged: (val) {
                setState(() => _selectedOrgType = val);
              },
              validator: (val) =>
                  val == null ? 'Please select organization type' : null,
            ),
          if (_isOtherOrgTypeSelected) ...[
            const SizedBox(height: 14),
            _buildFieldLabel('Specify Organization Type *'),
            const SizedBox(height: 6),
            TextFormField(
              controller: _otherOrgTypeController,
              textInputAction: TextInputAction.next,
              textCapitalization: TextCapitalization.words,
              inputFormatters: const [CapitalizeFirstLetterFormatter(words: true)],
              decoration: const InputDecoration(
                hintText: 'Enter type of organization',
              ),
              validator: (val) {
                if (!_isOtherOrgTypeSelected) return null;
                return (val == null || val.trim().isEmpty)
                    ? 'Please specify the type of organization'
                    : null;
              },
            ),
          ],
          const SizedBox(height: 16),

          // Contact Person
          _buildFieldLabel('Contact Person *'),
          const SizedBox(height: 6),
          TextFormField(
            controller: _contactPersonController,
            textInputAction: TextInputAction.next,
            textCapitalization: TextCapitalization.words,
            inputFormatters: const [CapitalizeFirstLetterFormatter(words: true)],
            decoration: const InputDecoration(
              hintText: 'Full name',
            ),
            validator: (val) =>
                val == null || val.trim().isEmpty ? 'Please enter contact person' : null,
          ),
          const SizedBox(height: 16),

          // Phone Number (International / Foreign supported)
          _buildFieldLabel('Contact Phone Number *'),
          const SizedBox(height: 6),
          CountryPhoneInputField(
            hintText: 'Enter phone number',
            controller: _phoneController,
            initialCountry: _selectedCountry,
            textInputAction: TextInputAction.next,
            onCountryChanged: (c) {
              setState(() {
                _selectedCountry = c;
              });
            },
          ),
          const SizedBox(height: 16),

          // Email
          _buildFieldLabel('Email *'),
          const SizedBox(height: 6),
          TextFormField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.done,
            decoration: const InputDecoration(
              hintText: 'organizer@institution.org',
            ),
            validator: (val) => Validators.validateEmail(
              val,
              fieldName: 'organizer email',
            ),
          ),
          const SizedBox(height: 28),

          // Continue Button
          CustomButton(
            text: 'Continue',
            onPressed: _handleContinue,
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _buildFieldLabel(String label) {
    return Text(
      label,
      style: GoogleFonts.inter(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: AppColors.textPrimary,
      ),
    );
  }
}

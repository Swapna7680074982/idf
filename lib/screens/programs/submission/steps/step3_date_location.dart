import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/theme.dart';
import '../../../../models/program_submission_model.dart';
import '../../../../widgets/custom_button.dart';
import '../../../../widgets/meta_location_fields.dart';

class Step3DateLocation extends StatefulWidget {
  final ProgramSubmissionModel model;
  final VoidCallback onContinue;

  const Step3DateLocation({
    super.key,
    required this.model,
    required this.onContinue,
  });

  @override
  State<Step3DateLocation> createState() => _Step3DateLocationState();
}

class _Step3DateLocationState extends State<Step3DateLocation> {
  final _formKey = GlobalKey<FormState>();
  final _startDateController = TextEditingController();
  final _endDateController = TextEditingController();
  final _venueController = TextEditingController();

  DateTime? _startDate;
  DateTime? _endDate;
  late MetaLocationValue _locationValue;

  @override
  void initState() {
    super.initState();
    _startDate = widget.model.startDate;
    _endDate = widget.model.endDate;
    if (_startDate != null) {
      _startDateController.text = _formatDate(_startDate!);
    }
    if (_endDate != null) {
      _endDateController.text = _formatDate(_endDate!);
    }
    _venueController.text = widget.model.venueAddress;
    _locationValue = MetaLocationValue(
      country: widget.model.country,
      countryCode: widget.model.countryCode,
      region: widget.model.regionState,
      city: widget.model.city,
      area: widget.model.area,
      pincode: widget.model.pincode,
    );
  }

  @override
  void dispose() {
    _startDateController.dispose();
    _endDateController.dispose();
    _venueController.dispose();
    super.dispose();
  }

  Future<void> _pickDate({required bool isStart}) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final first = isStart
        ? today
        : ((_startDate != null && !_startDate!.isBefore(today))
            ? DateTime(_startDate!.year, _startDate!.month, _startDate!.day)
            : today);
    final last = DateTime(now.year + 5);
    final initial = isStart
        ? (_startDate ?? today)
        : (_endDate ?? _startDate ?? today);

    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(first) ? first : (initial.isAfter(last) ? last : initial),
      firstDate: first,
      lastDate: last,
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: AppColors.primaryBlue,
              onPrimary: Colors.white,
              onSurface: Color(0xFF0F172A),
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked == null) return;
    setState(() {
      if (isStart) {
        _startDate = picked;
        _startDateController.text = _formatDate(picked);
        if (_endDate != null && _endDate!.isBefore(picked)) {
          _endDate = picked;
          _endDateController.text = _formatDate(picked);
        }
      } else {
        _endDate = picked;
        _endDateController.text = _formatDate(picked);
      }
    });
  }

  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: Colors.redAccent,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _handleContinue() {
    if (_startDate == null) {
      _showError('Please select a start date');
      return;
    }
    if (_endDate == null) {
      _showError('Please select an end date');
      return;
    }
    if (_endDate!.isBefore(_startDate!)) {
      _showError('End date cannot be earlier than start date');
      return;
    }
    if (_locationValue.country.trim().isEmpty) {
      _showError('Please select a country');
      return;
    }
    if (_locationValue.city.trim().isEmpty) {
      _showError('Please select or enter a city');
      return;
    }

    if (!(_formKey.currentState?.validate() ?? true)) {
      return;
    }

    widget.model.startDate = _startDate;
    widget.model.endDate = _endDate;
    widget.model.country = _locationValue.country.trim();
    widget.model.countryCode = _locationValue.countryCode.trim();
    widget.model.countryId = null;
    widget.model.regionState = _locationValue.region.trim();
    widget.model.regionId = null;
    widget.model.city = _locationValue.city.trim();
    widget.model.cityId = null;
    widget.model.area = _locationValue.area.trim();
    widget.model.pincode = _locationValue.pincode.trim();
    widget.model.venueAddress = _venueController.text.trim();
    widget.model.latitude = null;
    widget.model.longitude = null;

    widget.onContinue();
  }

  String _formatDate(DateTime date) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final dd = date.day.toString().padLeft(2, '0');
    return '$dd ${months[date.month - 1]} ${date.year}';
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

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Start Date
          _buildFieldLabel('Start Date *'),
          const SizedBox(height: 6),
          TextFormField(
            controller: _startDateController,
            readOnly: true,
            onTap: () => _pickDate(isStart: true),
            decoration: const InputDecoration(
              hintText: 'Select date',
              suffixIcon: Icon(
                Icons.calendar_today_outlined,
                size: 18,
                color: Color(0xFF64748B),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // End Date
          _buildFieldLabel('End Date *'),
          const SizedBox(height: 6),
          TextFormField(
            controller: _endDateController,
            readOnly: true,
            onTap: () => _pickDate(isStart: false),
            decoration: const InputDecoration(
              hintText: 'Select date',
              suffixIcon: Icon(
                Icons.calendar_today_outlined,
                size: 18,
                color: Color(0xFF64748B),
              ),
            ),
          ),
          const SizedBox(height: 16),

          MetaLocationSection(
            initialCountry: widget.model.country,
            initialCountryCode: widget.model.countryCode,
            initialRegion: widget.model.regionState,
            initialCity: widget.model.city,
            initialArea: widget.model.area,
            initialPincode: widget.model.pincode,
            requireRegion: false,
            requireCity: true,
            requireArea: false,
            requirePincode: false,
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

          // Venue (Optional)
          _buildFieldLabel('Venue (Optional)'),
          const SizedBox(height: 6),
          TextFormField(
            controller: _venueController,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.done,
            maxLines: 2,
            decoration: const InputDecoration(
              hintText: 'e.g., Carter Road Promenade, Community Hall',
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
}

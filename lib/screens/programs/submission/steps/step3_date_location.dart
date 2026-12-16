import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/theme.dart';
import '../../../../models/program_submission_model.dart';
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
  final _venueController = TextEditingController();

  DateTime? _startDate;
  DateTime? _endDate;
  late MetaLocationValue _locationValue;

  @override
  void initState() {
    super.initState();
    _startDate = widget.model.startDate;
    _endDate = widget.model.endDate;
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
    _venueController.dispose();
    super.dispose();
  }

  Future<void> _pickDate({required bool isStart}) async {
    final now = DateTime.now();
    final initial = isStart
        ? (_startDate ?? now)
        : (_endDate ?? _startDate ?? now);
    final first = isStart
        ? DateTime(now.year - 1)
        : (_startDate ?? DateTime(now.year - 1));
    final last = DateTime(now.year + 5);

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
        if (_endDate != null && _endDate!.isBefore(picked)) {
          _endDate = picked;
        }
      } else {
        _endDate = picked;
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

  Widget _buildDateField({
    required String label,
    required DateTime? date,
    required VoidCallback onTap,
  }) {
    final text = date != null ? _formatDate(date) : '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.inter(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF0F172A),
          ),
        ),
        const SizedBox(height: 8),
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFCBD5E1)),
            ),
            child: Row(
              children: [
                const Icon(Icons.calendar_today_rounded, size: 18, color: Color(0xFF64748B)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    text.isNotEmpty ? text : 'Select date',
                    style: GoogleFonts.inter(
                      fontSize: 14,
                      fontWeight: text.isNotEmpty ? FontWeight.w600 : FontWeight.w400,
                      color: text.isNotEmpty ? const Color(0xFF0F172A) : const Color(0xFF94A3B8),
                    ),
                  ),
                ),
                const Icon(Icons.arrow_drop_down_rounded, color: Color(0xFF64748B)),
              ],
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Dates & Location',
            style: GoogleFonts.inter(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: const Color(0xFF0F172A),
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Set your programme schedule and select Country, State, City, Area, and Pincode.',
            style: GoogleFonts.inter(
              fontSize: 13,
              color: const Color(0xFF64748B),
              height: 1.4,
            ),
          ),
          const SizedBox(height: 22),

          Row(
            children: [
              Expanded(
                child: _buildDateField(
                  label: 'Start Date *',
                  date: _startDate,
                  onTap: () => _pickDate(isStart: true),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildDateField(
                  label: 'End Date *',
                  date: _endDate,
                  onTap: () => _pickDate(isStart: false),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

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
          const SizedBox(height: 18),

          Text(
            'Venue (Optional)',
            style: GoogleFonts.inter(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: _venueController,
            textCapitalization: TextCapitalization.sentences,
            maxLines: 2,
            decoration: InputDecoration(
              hintText: 'e.g., Carter Road Promenade, Community Hall',
              hintStyle: GoogleFonts.inter(color: const Color(0xFF94A3B8), fontSize: 13.5),
              filled: true,
              fillColor: Colors.white,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: AppColors.primaryBlue, width: 1.5),
              ),
            ),
            style: GoogleFonts.inter(fontSize: 14.5, color: const Color(0xFF0F172A)),
          ),
          const SizedBox(height: 30),

          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton(
              onPressed: _handleContinue,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryBlue,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(26),
                ),
              ),
              child: Text(
                'Continue to Programme Content',
                style: GoogleFonts.inter(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }
}

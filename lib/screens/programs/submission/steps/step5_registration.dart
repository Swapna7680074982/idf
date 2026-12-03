import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/theme.dart';
import '../../../../core/capitalization_formatter.dart';
import '../../../../models/program_submission_model.dart';
import '../../../../widgets/custom_button.dart';
import '../../../certification/widgets/yes_no_selector.dart';

class Step5Registration extends StatefulWidget {
  final ProgramSubmissionModel model;
  final VoidCallback onContinue;

  const Step5Registration({
    super.key,
    required this.model,
    required this.onContinue,
  });

  @override
  State<Step5Registration> createState() => _Step5RegistrationState();
}

class _Step5RegistrationState extends State<Step5Registration> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _instructionsController;
  late TextEditingController _linkController;
  late TextEditingController _targetStepController;
  late bool _footStepRequired;

  @override
  void initState() {
    super.initState();
    _instructionsController =
        TextEditingController(text: widget.model.registrationInstructions);
    _linkController =
        TextEditingController(text: widget.model.registrationLink);
    _footStepRequired = widget.model.footStep;
    _targetStepController = TextEditingController(
      text: widget.model.targetStep != null && widget.model.targetStep! > 0
          ? widget.model.targetStep.toString()
          : '',
    );
  }

  @override
  void didUpdateWidget(covariant Step5Registration oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.model.registrationInstructions != _instructionsController.text &&
        widget.model.registrationInstructions != oldWidget.model.registrationInstructions) {
      _instructionsController.text = widget.model.registrationInstructions;
    }
    if (widget.model.registrationLink != _linkController.text &&
        widget.model.registrationLink != oldWidget.model.registrationLink) {
      _linkController.text = widget.model.registrationLink;
    }
    if (widget.model.footStep != oldWidget.model.footStep ||
        widget.model.targetStep != oldWidget.model.targetStep) {
      setState(() {
        _footStepRequired = widget.model.footStep;
        final newTarget = widget.model.targetStep != null && widget.model.targetStep! > 0
            ? widget.model.targetStep.toString()
            : '';
        if (_targetStepController.text != newTarget) {
          _targetStepController.text = newTarget;
        }
      });
    }
  }

  @override
  void dispose() {
    _instructionsController.dispose();
    _linkController.dispose();
    _targetStepController.dispose();
    super.dispose();
  }

  void _handleContinue() {
    if (_formKey.currentState?.validate() ?? false) {
      widget.model.registrationInstructions =
          _instructionsController.text.trim();
      String link = _linkController.text.trim();
      if (link.isNotEmpty && !link.startsWith('http://') && !link.startsWith('https://')) {
        link = 'https://$link';
      }
      widget.model.registrationLink = link;
      widget.model.footStep = _footStepRequired;
      widget.model.targetStep = _footStepRequired
          ? int.tryParse(_targetStepController.text.trim())
          : null;
      widget.onContinue();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _footStepRequired
                ? 'Please check your registration link and target steps'
                : 'Please enter a valid registration link or leave it blank',
          ),
          backgroundColor: const Color(0xFFEF4444),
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
          // Registration Instructions
          _buildFieldLabel('Registration Instructions (Optional)'),
          const SizedBox(height: 6),
          TextFormField(
            controller: _instructionsController,
            maxLines: 4,
            minLines: 3,
            textCapitalization: TextCapitalization.sentences,
            inputFormatters: const [CapitalizeFirstLetterFormatter(words: false)],
            style: GoogleFonts.inter(
              fontSize: 14,
              color: AppColors.textPrimary,
            ),
            decoration: const InputDecoration(
              hintText: 'How can participants register? (e.g. Free walk-in, RSVP via link)',
              alignLabelWithHint: true,
              contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            ),
          ),
          const SizedBox(height: 18),

          // Registration Link
          _buildFieldLabel('Registration Link (Optional)'),
          const SizedBox(height: 6),
          TextFormField(
            controller: _linkController,
            keyboardType: TextInputType.url,
            textInputAction: TextInputAction.done,
            style: GoogleFonts.inter(
              fontSize: 14,
              color: AppColors.textPrimary,
            ),
            decoration: const InputDecoration(
              hintText: 'https://idf.org/register or idf.org/register',
              contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            ),
            validator: (val) {
              if (val != null && val.trim().isNotEmpty) {
                final text = val.trim();
                if (!text.startsWith('http://') && !text.startsWith('https://')) {
                  if (!text.contains('.')) {
                    return 'Please enter a valid website link';
                  }
                }
              }
              return null;
            },
          ),
          const SizedBox(height: 18),

          // Does Foot Steps Required?
          YesNoSelector(
            question: 'Does foot steps required?',
            value: _footStepRequired,
            onChanged: (val) {
              setState(() {
                _footStepRequired = val;
                if (!val) {
                  _targetStepController.clear();
                }
              });
            },
          ),

          if (_footStepRequired) ...[
            const SizedBox(height: 4),
            _buildFieldLabel('Target Steps *'),
            const SizedBox(height: 6),
            TextFormField(
              controller: _targetStepController,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              textInputAction: TextInputAction.done,
              style: GoogleFonts.inter(
                fontSize: 14,
                color: AppColors.textPrimary,
              ),
              decoration: const InputDecoration(
                hintText: 'e.g. 5000',
                suffixText: 'steps',
                contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              ),
              validator: (val) {
                if (!_footStepRequired) return null;
                final parsed = int.tryParse(val?.trim() ?? '');
                if (parsed == null || parsed <= 0) {
                  return 'Please enter target steps (e.g. 5000)';
                }
                return null;
              },
            ),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 24),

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
        fontSize: 13.5,
        fontWeight: FontWeight.w600,
        color: const Color(0xFF334155),
      ),
    );
  }
}

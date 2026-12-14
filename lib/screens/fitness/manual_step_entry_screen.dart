import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/theme.dart';
import '../../providers/step_tracker_controller.dart';
import '../../services/api_client.dart';
import '../../services/api_config.dart';
import '../../services/footstep_service.dart';
import '../../widgets/custom_button.dart';
import '../../widgets/edit_step_target_dialog.dart';
import 'fitness_history_screen.dart';

class ManualStepEntryScreen extends StatefulWidget {
  final int? targetSteps;
  final String? programTitle;
  final String? programId;

  const ManualStepEntryScreen({
    super.key,
    this.targetSteps,
    this.programTitle,
    this.programId,
  });

  @override
  State<ManualStepEntryScreen> createState() => _ManualStepEntryScreenState();
}

class _ManualStepEntryScreenState extends State<ManualStepEntryScreen> {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _stepsController = TextEditingController();
  final ImagePicker _picker = ImagePicker();
  final StepTrackerController _controller = StepTrackerController.instance;

  int _enteredSteps = 0;
  double _distanceKm = 0.0;
  int _calories = 0;
  double _activeTimeMinutes = 0.0;

  // Supporting Document state
  bool _isUploadingDoc = false;
  bool _isSubmitting = false;
  bool _showDocError = false;
  File? _selectedFile;
  String? _uploadedFileName;
  String? _uploadedFileUrl;
  int? _uploadedFileId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final pid = int.tryParse(widget.programId ?? '');
      _controller.setProgramContext(
        programId: pid,
        targetSteps: widget.targetSteps != null && widget.targetSteps! > 0
            ? widget.targetSteps!.toDouble()
            : null,
      );
      _controller.fetchLatestTargetFromServer();
      _controller.syncTodayStepsFromServer(programId: pid);
    });
  }

  @override
  void dispose() {
    _stepsController.dispose();
    super.dispose();
  }

  void _onStepsChanged(String value) {
    final parsed = int.tryParse(value.trim()) ?? 0;
    setState(() {
      _enteredSteps = parsed < 0 ? 0 : parsed;
      _distanceKm = StepTrackerController.calculateDistanceKm(_enteredSteps);
      _calories = StepTrackerController.calculateCalories(_enteredSteps);
      _activeTimeMinutes =
          StepTrackerController.calculateActiveTimeMinutes(_enteredSteps);
    });
  }

  Future<void> _uploadPickedFile(File file, String fallbackName) async {
    setState(() {
      _selectedFile = file;
      _isUploadingDoc = true;
      _showDocError = false;
    });

    try {
      final uploaded = await FootstepService.uploadHistoryDocument(file);
      if (mounted) {
        final resolvedUrl = uploaded.documentUrl.isNotEmpty
            ? uploaded.documentUrl
            : ApiConfig.resolveMediaUrl(uploaded.storageUrl);
        setState(() {
          _uploadedFileId = uploaded.documentFileId;
          _uploadedFileName = uploaded.documentName.isNotEmpty
              ? uploaded.documentName
              : fallbackName;
          _uploadedFileUrl = resolvedUrl;
          _isUploadingDoc = false;
          _showDocError = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Document uploaded successfully.'),
            backgroundColor: AppColors.primaryBlue,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isUploadingDoc = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to upload document: $e'),
            backgroundColor: const Color(0xFFDC2626),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Future<void> _pickImageDocument(ImageSource source) async {
    if (_isUploadingDoc) return;
    try {
      final XFile? picked = await _picker.pickImage(
        source: source,
        imageQuality: 85,
      );
      if (picked != null) {
        await _uploadPickedFile(File(picked.path), picked.name);
      }
    } on PlatformException catch (e) {
      if (e.code == 'already_active') return;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not access image. Please check permissions.'),
            backgroundColor: Color(0xFFDC2626),
          ),
        );
      }
    } catch (_) {}
  }

  Future<void> _pickFileDocument() async {
    if (_isUploadingDoc) return;
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'doc', 'docx', 'jpg', 'jpeg', 'png'],
      );
      if (files.isNotEmpty && files.first.path != null) {
        final f = files.first;
        await _uploadPickedFile(File(f.path!), f.name);
      }
    } catch (e) {
      debugPrint('Error picking file: $e');
    }
  }

  void _showDocumentPickerModal() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFCBD5E1),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'Upload Supporting Document',
                style: GoogleFonts.inter(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Required for Offline step logs (Screenshot, Photo or PDF)',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                  fontSize: 12,
                  color: const Color(0xFF64748B),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: _buildPickerChoice(
                      icon: Icons.camera_alt_rounded,
                      iconColor: AppColors.primaryBlue,
                      bgColor: AppColors.infoCardBg,
                      label: 'Camera',
                      onTap: () {
                        Navigator.pop(ctx);
                        _pickImageDocument(ImageSource.camera);
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _buildPickerChoice(
                      icon: Icons.photo_library_rounded,
                      iconColor: const Color(0xFFD97706),
                      bgColor: const Color(0xFFFEF3C7),
                      label: 'Gallery',
                      onTap: () {
                        Navigator.pop(ctx);
                        _pickImageDocument(ImageSource.gallery);
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _buildPickerChoice(
                      icon: Icons.description_rounded,
                      iconColor: const Color(0xFF475569),
                      bgColor: const Color(0xFFF1F5F9),
                      label: 'PDF / Doc',
                      onTap: () {
                        Navigator.pop(ctx);
                        _pickFileDocument();
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPickerChoice({
    required IconData icon,
    required Color iconColor,
    required Color bgColor,
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: AppColors.cardBackground,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: bgColor,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: iconColor, size: 22),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmAndSubmitManualEntry() async {
    if (_controller.isMobileDisabled || _controller.isEnrolled == false) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    if (_isUploadingDoc) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please wait for the document upload to finish.'),
          backgroundColor: Color(0xFFD97706),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    // Supporting document upload is required for manual step entry
    if (_uploadedFileName == null || _uploadedFileName!.isEmpty) {
      setState(() {
        _showDocError = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Please upload a supporting document before submitting steps.',
          ),
          backgroundColor: Color(0xFFDC2626),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 20),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                height: 60,
                width: 60,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color(0xFFDCFCE7),
                ),
                child: const Icon(
                  Icons.send_rounded,
                  color: Color(0xFF16A34A),
                  size: 28,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Submit Manual Steps?',
                style: GoogleFonts.inter(
                  fontSize: 18.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '$_enteredSteps steps (${_distanceKm.toStringAsFixed(2)} km • $_calories kcal • ${_activeTimeMinutes.toStringAsFixed(1)} min)',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primaryDark,
                ),
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFFBEB),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFFDE68A)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.info_outline_rounded,
                      color: Color(0xFFD97706),
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'One-Time Submission: Once submitted, your steps are saved to History and the Submit button will be disabled for this programme.',
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF92400E),
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () => Navigator.pop(ctx, false),
                      child: Text(
                        'Cancel',
                        style: GoogleFonts.inter(
                          fontWeight: FontWeight.w700,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        elevation: 0,
                        backgroundColor: const Color(0xFF16A34A),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () => Navigator.pop(ctx, true),
                      child: Text(
                        'Submit Steps',
                        style: GoogleFonts.inter(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    if (confirmed == true) {
      await _submitManualEntry();
    }
  }

  Future<void> _submitManualEntry() async {

    setState(() {
      _isSubmitting = true;
    });

    try {
      await _controller.logManualSteps(
        walkedSteps: _enteredSteps,
        distance: _distanceKm,
        calories: _calories,
        activeTimeMinutes: _activeTimeMinutes,
        status: 'offline',
        programId: int.tryParse(widget.programId ?? ''),
        documentFile: _selectedFile,
        fileId: _uploadedFileId,
        documentUrl: _uploadedFileUrl,
      );

      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Logged $_enteredSteps steps ($_distanceKm km, $_calories kcal, $_activeTimeMinutes min) successfully!',
            ),
            backgroundColor: const Color(0xFF16A34A),
            behavior: SnackBarBehavior.floating,
          ),
        );
        Navigator.of(context).pop(true);
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.displayMessage),
            backgroundColor: const Color(0xFFDC2626),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to submit steps: $e'),
            backgroundColor: const Color(0xFFDC2626),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final bool isLockedOrNotEnrolled =
            _controller.isEnrolled == false || _controller.isMobileDisabled;

        return Scaffold(
          backgroundColor: AppColors.cardBackground,
          body: Column(
            children: [
              // Header
              Container(
                width: double.infinity,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [AppColors.primaryDark, AppColors.primaryBlue],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.vertical(
                    bottom: Radius.circular(24),
                  ),
                ),
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 20),
                    child: Row(
                      children: [
                        IconButton(
                          icon: const Icon(
                            Icons.arrow_back_ios_new_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Manual Step Entry',
                                style: GoogleFonts.inter(
                                  color: Colors.white,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              InkWell(
                                onTap: () => showEditStepTargetDialog(
                                  context,
                                  _controller,
                                ),
                                borderRadius: BorderRadius.circular(8),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 2,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        'Target: ${_controller.goal.toInt()} steps',
                                        style: GoogleFonts.inter(
                                          color: Colors.white.withAlpha(230),
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      const SizedBox(width: 5),
                                      const Icon(
                                        Icons.edit_rounded,
                                        size: 13,
                                        color: Colors.white,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Step History',
                          icon: const Icon(
                            Icons.history_rounded,
                            color: Colors.white,
                          ),
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => FitnessHistoryScreen(
                                  programId: widget.programId,
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              Expanded(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 32),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (isLockedOrNotEnrolled) ...[
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(14),
                            margin: const EdgeInsets.only(bottom: 16),
                            decoration: BoxDecoration(
                              color: _controller.isAlreadySubmitted &&
                                      _controller.isEnrolled != false
                                  ? const Color(0xFFF0FDF4)
                                  : const Color(0xFFFEF2F2),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: _controller.isAlreadySubmitted &&
                                        _controller.isEnrolled != false
                                    ? const Color(0xFFBBF7D0)
                                    : const Color(0xFFFECACA),
                              ),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  _controller.isAlreadySubmitted &&
                                          _controller.isEnrolled != false
                                      ? Icons.check_circle_outline_rounded
                                      : Icons.lock_outline_rounded,
                                  color: _controller.isAlreadySubmitted &&
                                          _controller.isEnrolled != false
                                      ? const Color(0xFF16A34A)
                                      : const Color(0xFFDC2626),
                                  size: 20,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    _controller.isEnrolled == false
                                        ? 'Please enroll in this program before submitting steps.'
                                        : _controller.submissionLock?.lockedByWeb ==
                                                true
                                            ? 'Step tracking was already submitted from web for this program.'
                                            : 'Steps have already been submitted for this programme. The Submit button is disabled.',
                                    style: GoogleFonts.inter(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: _controller.isAlreadySubmitted &&
                                              _controller.isEnrolled != false
                                          ? const Color(0xFF166534)
                                          : const Color(0xFFB91C1C),
                                      height: 1.4,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        // 1. Walked Steps Input Card
                        Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Steps Walked *',
                            style: GoogleFonts.inter(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 8),
                          TextFormField(
                            controller: _stepsController,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            onChanged: _onStepsChanged,
                            style: GoogleFonts.inter(
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                            decoration: InputDecoration(
                              hintText: 'e.g. 5000',
                              prefixIcon: const Icon(
                                Icons.directions_walk_rounded,
                                color: AppColors.primaryBlue,
                              ),
                              suffixText: 'steps',
                              suffixStyle: GoogleFonts.inter(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF64748B),
                              ),
                            ),
                            validator: (val) {
                              final parsed = int.tryParse(val?.trim() ?? '');
                              if (parsed == null || parsed <= 0) {
                                return 'Please enter walked steps greater than 0';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 16),

                          // Live Calculated Metrics Grid
                          Text(
                            'AUTO-CALCULATED SESSION METRICS',
                            style: GoogleFonts.inter(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: const Color(0xFF64748B),
                              letterSpacing: 0.6,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: _buildCalculatedMetricBox(
                                  icon: Icons.straighten_rounded,
                                  color: AppColors.primaryBlue,
                                  label: 'Distance',
                                  value: '${_distanceKm.toStringAsFixed(2)} km',
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _buildCalculatedMetricBox(
                                  icon: Icons.local_fire_department_rounded,
                                  color: const Color(0xFFEA580C),
                                  label: 'Calories',
                                  value: '$_calories kcal',
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _buildCalculatedMetricBox(
                                  icon: Icons.timer_outlined,
                                  color: const Color(0xFF0D9488),
                                  label: 'Active Time',
                                  value:
                                      '${_activeTimeMinutes.toStringAsFixed(1)} min',
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // 2. Supporting Document Upload
                    Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: _showDocError
                                ? const Color(0xFFEF4444)
                                : AppColors.border,
                            width: _showDocError ? 1.4 : 1.1,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Supporting Document *',
                              style: GoogleFonts.inter(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Upload step proof photo, screenshot, or PDF document.',
                              style: GoogleFonts.inter(
                                fontSize: 12,
                                color: const Color(0xFF64748B),
                              ),
                            ),
                            const SizedBox(height: 12),
                            if (_uploadedFileName == null)
                              InkWell(
                                onTap: _showDocumentPickerModal,
                                borderRadius: BorderRadius.circular(14),
                                child: Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 22,
                                    horizontal: 16,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _showDocError
                                        ? const Color(0xFFFEF2F2)
                                        : AppColors.cardBackground,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: _showDocError
                                          ? const Color(0xFFEF4444)
                                          : const Color(0xFFCBD5E1),
                                    ),
                                  ),
                                  child: Column(
                                    children: [
                                      if (_isUploadingDoc)
                                        const SizedBox(
                                          width: 28,
                                          height: 28,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2.5,
                                            color: AppColors.primaryBlue,
                                          ),
                                        )
                                      else
                                        const Icon(
                                          Icons.cloud_upload_outlined,
                                          size: 28,
                                          color: AppColors.primaryBlue,
                                        ),
                                      const SizedBox(height: 8),
                                      Text(
                                        _isUploadingDoc
                                            ? 'Uploading document...'
                                            : 'Tap to Upload Document',
                                        style: GoogleFonts.inter(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w600,
                                          color: AppColors.primaryBlue,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        'JPG, PNG, PDF, DOC, DOCX (Max 10MB)',
                                        style: GoogleFonts.inter(
                                          fontSize: 11.5,
                                          color: const Color(0xFF64748B),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              )
                            else
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 12,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.cardBackground,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: AppColors.border),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 36,
                                      height: 36,
                                      decoration: BoxDecoration(
                                        color: AppColors.infoCardBg,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: const Icon(
                                        Icons.insert_drive_file_rounded,
                                        color: AppColors.primaryBlue,
                                        size: 20,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            _uploadedFileName!,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: GoogleFonts.inter(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                              color: AppColors.textPrimary,
                                            ),
                                          ),
                                          Text(
                                            _uploadedFileId != null &&
                                                    _uploadedFileId! > 0
                                                ? 'Uploaded (ID: $_uploadedFileId)'
                                                : 'Attached',
                                            style: GoogleFonts.inter(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w500,
                                              color: const Color(0xFF16A34A),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    IconButton(
                                      icon: const Icon(
                                        Icons.close_rounded,
                                        size: 18,
                                        color: Color(0xFF64748B),
                                      ),
                                      onPressed: () {
                                        setState(() {
                                          _selectedFile = null;
                                          _uploadedFileName = null;
                                          _uploadedFileUrl = null;
                                          _uploadedFileId = null;
                                        });
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            if (_showDocError) ...[
                              const SizedBox(height: 10),
                              Text(
                                'Supporting document upload is required.',
                                style: GoogleFonts.inter(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xFFDC2626),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),

                    const SizedBox(height: 26),
                    CustomButton(
                      text: isLockedOrNotEnrolled
                          ? (_controller.isAlreadySubmitted
                              ? 'Already Submitted'
                              : 'Submission Disabled')
                          : 'Submit Steps',
                      isEnabled: !isLockedOrNotEnrolled,
                      isLoading: _isSubmitting,
                      onPressed: isLockedOrNotEnrolled
                          ? null
                          : _confirmAndSubmitManualEntry,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
      },
    );
  }

  Widget _buildCalculatedMetricBox({
    required IconData icon,
    required Color color,
    required String label,
    required String value,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 17, color: color),
          const SizedBox(height: 6),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.inter(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            label,
            style: GoogleFonts.inter(
              fontSize: 10.5,
              color: const Color(0xFF64748B),
            ),
          ),
        ],
      ),
    );
  }
}

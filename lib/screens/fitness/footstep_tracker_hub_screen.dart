import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/theme.dart';
import '../../providers/step_tracker_controller.dart';
import '../../widgets/edit_step_target_dialog.dart';
import 'fitness_history_screen.dart';
import 'fitness_step_tracker_screen.dart';
import 'manual_step_entry_screen.dart';

class FootstepTrackerHubScreen extends StatefulWidget {
  final int? targetSteps;
  final String? programTitle;
  final String? programId;
  final bool isRegistered;
  final bool isOrganizer;

  const FootstepTrackerHubScreen({
    super.key,
    this.targetSteps,
    this.programTitle,
    this.programId,
    this.isRegistered = false,
    this.isOrganizer = false,
  });

  @override
  State<FootstepTrackerHubScreen> createState() =>
      _FootstepTrackerHubScreenState();
}

class _FootstepTrackerHubScreenState extends State<FootstepTrackerHubScreen> {
  final StepTrackerController _controller = StepTrackerController.instance;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          (widget.isRegistered || widget.isOrganizer) &&
          (widget.programId?.trim().isNotEmpty ?? false)) {
        final int? pid = int.tryParse(widget.programId ?? '');
        _controller.setProgramContext(
          programId: pid,
          targetSteps: widget.targetSteps != null && widget.targetSteps! > 0
              ? widget.targetSteps!.toDouble()
              : null,
          isOrganizer: widget.isOrganizer,
        );
        _controller.fetchLatestTargetFromServer();
        _controller.syncTodayStepsFromServer(programId: pid);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if ((!widget.isRegistered && !widget.isOrganizer) ||
        (widget.programId?.trim().isEmpty ?? true)) {
      return Scaffold(
        backgroundColor: AppColors.cardBackground,
        appBar: AppBar(
          backgroundColor: AppColors.primaryBlue,
          foregroundColor: Colors.white,
          title: Text(
            'Fitness Step Tracker',
            style: GoogleFonts.inter(fontSize: 17, fontWeight: FontWeight.w700),
          ),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 60,
                  height: 60,
                  decoration: const BoxDecoration(
                    color: Color(0xFFE2E8F0),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.lock_outline_rounded,
                    size: 28,
                    color: Color(0xFF475569),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Registration Required',
                  style: GoogleFonts.inter(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'The step counter feature is accessible only to individuals registered in a physical activity programme.',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.inter(
                    fontSize: 13.5,
                    color: const Color(0xFF64748B),
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 20),
                ElevatedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryBlue,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text('Go Back'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        return Scaffold(
          backgroundColor: AppColors.cardBackground,
          body: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Brand Gradient Header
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
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 22),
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
                                  'Fitness Step Tracker',
                                  style: GoogleFonts.inter(
                                    color: Colors.white,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                if (widget.programTitle != null &&
                                    widget.programTitle!.isNotEmpty)
                                  Text(
                                    widget.programTitle!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.inter(
                                      color: Colors.white.withAlpha(220),
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Step History',
                            icon: const Icon(Icons.history_rounded, color: Colors.white),
                            onPressed: () {
                              Navigator.of(context)
                                  .push(
                                    MaterialPageRoute(
                                      builder: (_) => FitnessHistoryScreen(
                                        programId: widget.programId,
                                      ),
                                    ),
                                  )
                                  .then((_) => _controller.syncTodayStepsFromServer(
                                        programId: int.tryParse(widget.programId ?? ''),
                                      ));
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_controller.isEnrolled == false ||
                          _controller.isMobileDisabled) ...[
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
                                      ? 'You are not enrolled in this program yet. Enroll first to submit steps.'
                                      : _controller.submissionLock?.lockedByWeb ==
                                              true
                                          ? 'Step tracking for this program was already submitted via web. Mobile submission is disabled.'
                                          : _controller.isAlreadySubmitted
                                              ? 'Steps have already been submitted for this programme. Submission buttons are disabled.'
                                              : 'Mobile step submission is disabled for this program.',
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

                      // Step Target Summary Card with Edit Option
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        margin: const EdgeInsets.only(bottom: 16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: AppColors.infoCardBg,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Icon(
                                Icons.flag_rounded,
                                color: AppColors.primaryBlue,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Step Target',
                                    style: GoogleFonts.inter(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: const Color(0xFF64748B),
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${_controller.goal.toInt()} steps',
                                    style: GoogleFonts.inter(
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            TextButton.icon(
                              onPressed: () => _showEditTargetDialog(context),
                              icon: const Icon(Icons.edit_rounded, size: 15),
                              label: Text(
                                'Edit Target',
                                style: GoogleFonts.inter(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              style: TextButton.styleFrom(
                                foregroundColor: AppColors.primaryBlue,
                                backgroundColor: AppColors.infoCardBg,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      Text(
                        'Choose Tracking Mode',
                        style: GoogleFonts.inter(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Track live via device sensor, log steps manually, or review past sessions.',
                        style: GoogleFonts.inter(
                          fontSize: 12.5,
                          color: const Color(0xFF64748B),
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Option 1: Automatic Calculation (Sensor)
                      _buildOptionCard(
                        icon: Icons.sensors_rounded,
                        iconBg: AppColors.infoCardBg,
                        iconColor: AppColors.primaryBlue,
                        badgeLabel: _controller.isMobileDisabled
                            ? 'SUBMITTED'
                            : 'AUTOMATIC',
                        badgeBg: _controller.isMobileDisabled
                            ? const Color(0xFFE2E8F0)
                            : AppColors.infoCardBg,
                        badgeColor: _controller.isMobileDisabled
                            ? const Color(0xFF64748B)
                            : AppColors.primaryBlue,
                        title: 'Automatic Step Calculation',
                        subtitle:
                            'Use your phone\'s motion sensor to automatically count walked steps, distance, calories & active time.',
                        isDisabled: _controller.isMobileDisabled ||
                            _controller.isEnrolled == false,
                        onTap: () {
                          if (!_canStartMobileSubmission()) return;
                          Navigator.of(context)
                              .push(
                                MaterialPageRoute(
                                  builder: (_) => FitnessStepTrackerScreen(
                                    targetSteps: widget.targetSteps,
                                    programTitle: widget.programTitle,
                                    programId: widget.programId,
                                  ),
                                ),
                              )
                              .then((_) => _controller.syncTodayStepsFromServer(
                                    programId: int.tryParse(widget.programId ?? ''),
                                  ));
                        },
                      ),
                      const SizedBox(height: 12),

                      // Option 2: Manual Entry
                      _buildOptionCard(
                        icon: Icons.edit_note_rounded,
                        iconBg: const Color(0xFFECFDF5),
                        iconColor: const Color(0xFF0D9488),
                        badgeLabel: _controller.isMobileDisabled
                            ? 'SUBMITTED'
                            : 'MANUAL',
                        badgeBg: _controller.isMobileDisabled
                            ? const Color(0xFFE2E8F0)
                            : const Color(0xFFDCFCE7),
                        badgeColor: _controller.isMobileDisabled
                            ? const Color(0xFF64748B)
                            : const Color(0xFF15803D),
                        title: 'Manual Step Entry',
                        subtitle:
                            'Enter total steps walked manually to auto-calculate metrics and upload proof document.',
                        isDisabled: _controller.isMobileDisabled ||
                            _controller.isEnrolled == false,
                        onTap: () {
                          if (!_canStartMobileSubmission()) return;
                          Navigator.of(context)
                              .push(
                                MaterialPageRoute(
                                  builder: (_) => ManualStepEntryScreen(
                                    targetSteps: widget.targetSteps,
                                    programTitle: widget.programTitle,
                                    programId: widget.programId,
                                  ),
                                ),
                              )
                              .then((_) => _controller.syncTodayStepsFromServer(
                                    programId: int.tryParse(widget.programId ?? ''),
                                  ));
                        },
                      ),
                      const SizedBox(height: 12),

                      // Option 3: History
                      _buildOptionCard(
                        icon: Icons.history_rounded,
                        iconBg: const Color(0xFFFEF3C7),
                        iconColor: const Color(0xFFD97706),
                        badgeLabel: 'LOGS',
                        badgeBg: const Color(0xFFFEF3C7),
                        badgeColor: const Color(0xFFB45309),
                        title: 'Step Tracker History',
                        subtitle:
                            'View daily totals, synced step sessions, and filter logs by date.',
                        onTap: () {
                          Navigator.of(context)
                              .push(
                                MaterialPageRoute(
                                  builder: (_) => FitnessHistoryScreen(
                                    programId: widget.programId,
                                  ),
                                ),
                              )
                              .then((_) => _controller.syncTodayStepsFromServer(
                                    programId: int.tryParse(widget.programId ?? ''),
                                  ));
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showEditTargetDialog(BuildContext context) {
    showEditStepTargetDialog(context, _controller);
  }

  bool _canStartMobileSubmission() {
    if (_controller.isEnrolled == false) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enroll in this program before submitting steps.'),
          backgroundColor: Color(0xFFDC2626),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return false;
    }
    if (_controller.isMobileDisabled) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _controller.submissionLock?.lockedByWeb == true
                ? 'Step tracking was already submitted from web for this program.'
                : 'Steps have already been submitted for this programme. Submission is disabled.',
          ),
          backgroundColor: const Color(0xFFDC2626),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return false;
    }
    return true;
  }

  Widget _buildOptionCard({
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    required String badgeLabel,
    required Color badgeBg,
    required Color badgeColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    bool isDisabled = false,
  }) {
    return Opacity(
      opacity: isDisabled ? 0.62 : 1.0,
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.border, width: 1.1),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withAlpha(5),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: isDisabled ? const Color(0xFFF1F5F9) : iconBg,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      icon,
                      color: isDisabled ? const Color(0xFF94A3B8) : iconColor,
                      size: 25,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                title,
                                style: GoogleFonts.inter(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2.5,
                              ),
                              decoration: BoxDecoration(
                                color: badgeBg,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                badgeLabel,
                                style: GoogleFonts.inter(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w800,
                                  color: badgeColor,
                                  letterSpacing: 0.4,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        Text(
                          subtitle,
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            color: const Color(0xFF64748B),
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: Icon(
                      isDisabled
                          ? Icons.lock_outline_rounded
                          : Icons.chevron_right_rounded,
                      color: const Color(0xFF94A3B8),
                      size: isDisabled ? 18 : 22,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

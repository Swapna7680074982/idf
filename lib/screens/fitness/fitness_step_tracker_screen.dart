import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
// import '../../core/badge_utils.dart';
import '../../core/theme.dart';
import '../../providers/step_tracker_controller.dart';
import '../../widgets/edit_step_target_dialog.dart';
import 'fitness_history_screen.dart';

class FitnessStepTrackerScreen extends StatefulWidget {
  final int? targetSteps;
  final String? programTitle;
  final String? programId;

  const FitnessStepTrackerScreen({
    super.key,
    this.targetSteps,
    this.programTitle,
    this.programId,
  });

  @override
  State<FitnessStepTrackerScreen> createState() =>
      _FitnessStepTrackerScreenState();
}

class _FitnessStepTrackerScreenState extends State<FitnessStepTrackerScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;
  final StepTrackerController _controller = StepTrackerController.instance;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        final int? pid = int.tryParse(widget.programId ?? '');
        _controller.setProgramContext(
          programId: pid,
          targetSteps: widget.targetSteps != null && widget.targetSteps! > 0
              ? widget.targetSteps!.toDouble()
              : null,
        );
        _controller.fetchLatestTargetFromServer();
        _controller.syncTodayStepsFromServer(programId: pid);
      }
    });
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  void _showEditTargetDialog(BuildContext context) {
    showEditStepTargetDialog(context, _controller);
  }

  void _showPausedInfoPopup(BuildContext context) {
    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20),
        child: Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withAlpha(30),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                height: 64,
                width: 64,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFFFEF3C7),
                ),
                child: const Icon(
                  Icons.pause_rounded,
                  color: Color(0xFFD97706),
                  size: 34,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Tracking Paused',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Your ${_controller.steps} walked steps are saved on this device and have NOT been submitted yet.',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                  fontSize: 13.5,
                  color: const Color(0xFF475569),
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.infoCardBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFBAE6FD)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.info_outline_rounded,
                      color: AppColors.primaryBlue,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Steps are sent only when you click Submit. Tap Resume to continue walking, or Submit when finished.',
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primaryDark,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        side: const BorderSide(color: AppColors.border),
                      ),
                      onPressed: () {
                        Navigator.pop(ctx);
                        _controller.startTracking();
                      },
                      child: Text(
                        'Resume',
                        style: GoogleFonts.inter(
                          color: AppColors.primaryBlue,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        elevation: 0,
                        backgroundColor: AppColors.primaryBlue,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () => Navigator.pop(ctx),
                      child: Text(
                        'OK',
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
  }

  void _showSubmitConfirmationPopup(BuildContext context) {
    final sessionSteps = _controller.steps;
    final sessionDist = StepTrackerController.calculateDistanceKm(sessionSteps);
    final sessionCal = StepTrackerController.calculateCalories(sessionSteps);
    final sessionSecs = _controller.activeSeconds;
    final mins = sessionSecs ~/ 60;
    final secs = sessionSecs % 60;
    final sessionTime = '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';

    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20),
        child: Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withAlpha(30),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                height: 64,
                width: 64,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color(0xFFDCFCE7),
                ),
                child: const Icon(
                  Icons.send_rounded,
                  color: Color(0xFF16A34A),
                  size: 30,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Submit Final Steps?',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: AppColors.cardBackground,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  children: [
                    Text(
                      '$sessionSteps steps',
                      style: GoogleFonts.inter(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primaryDark,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${sessionDist.toStringAsFixed(2)} km  •  $sessionCal kcal  •  $sessionTime',
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF64748B),
                      ),
                    ),
                  ],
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
                        'One-Time Submission: Steps are sent only on Submit and saved to History. After submitting once, tracking & submit buttons will be disabled for this programme.',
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
              const SizedBox(height: 8),
              Text(
                'Want to walk more first? Tap Cancel and use Pause instead.',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                  fontSize: 11.5,
                  color: const Color(0xFF64748B),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        side: const BorderSide(color: AppColors.border),
                      ),
                      onPressed: () => Navigator.pop(ctx),
                      child: Text(
                        'Cancel',
                        style: GoogleFonts.inter(
                          color: AppColors.textSecondary,
                          fontWeight: FontWeight.w700,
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
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () async {
                        Navigator.pop(ctx);
                        final ok = await _controller.submitSessionSteps();
                        if (!mounted) return;
                        if (ok) {
                          _showSubmittedSuccessDialog(sessionSteps);
                        } else if (_controller.lastSyncError != null &&
                            _controller.lastSyncError!.isNotEmpty) {
                          ScaffoldMessenger.of(this.context).showSnackBar(
                            SnackBar(
                              content: Text(_controller.lastSyncError!),
                              backgroundColor: const Color(0xFFDC2626),
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                        }
                      },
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
  }

  void _showSubmittedSuccessDialog(int submittedSteps) {
    showDialog(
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
                height: 64,
                width: 64,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color(0xFFDCFCE7),
                ),
                child: const Icon(
                  Icons.check_circle_rounded,
                  color: Color(0xFF16A34A),
                  size: 36,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Steps Submitted!',
                style: GoogleFonts.inter(
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '$submittedSteps steps have been submitted to your History. Further submissions for this programme are now disabled.',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                  fontSize: 13,
                  color: const Color(0xFF475569),
                  height: 1.45,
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
                      onPressed: () {
                        Navigator.pop(ctx);
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => FitnessHistoryScreen(
                              programId: widget.programId,
                            ),
                          ),
                        );
                      },
                      child: Text(
                        'View History',
                        style: GoogleFonts.inter(
                          fontWeight: FontWeight.w700,
                          color: AppColors.primaryBlue,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        elevation: 0,
                        backgroundColor: AppColors.primaryBlue,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () => Navigator.pop(ctx),
                      child: Text(
                        'Done',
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
  }

  void _showResetConfirmation(BuildContext context) {
    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (ctx) {
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(horizontal: 20),
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(28),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withAlpha(30),
                  blurRadius: 25,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  height: 76,
                  width: 76,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      colors: [
                        const Color(0xFFDC2626),
                        const Color(0xFFEF4444).withAlpha(200),
                      ],
                    ),
                  ),
                  child: const Icon(
                    Icons.refresh_rounded,
                    color: Colors.white,
                    size: 36,
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  'Reset Step Tracker?',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.inter(
                    fontSize: 21,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'This will clear your unsubmitted session steps and active timer without sending them to the server.\n\nAre you sure you want to continue?',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.inter(
                    fontSize: 13.5,
                    color: const Color(0xFF64748B),
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 24),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 50,
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            side: const BorderSide(
                              color: AppColors.border,
                              width: 1.2,
                            ),
                          ),
                          onPressed: () => Navigator.pop(ctx),
                          child: Text(
                            'Cancel',
                            style: GoogleFonts.inter(
                              color: AppColors.textSecondary,
                              fontWeight: FontWeight.w700,
                              fontSize: 14.5,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: SizedBox(
                        height: 50,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            elevation: 0,
                            backgroundColor: const Color(0xFFDC2626),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          onPressed: () {
                            _controller.resetTracking();
                            Navigator.pop(ctx);
                          },
                          child: Text(
                            'Reset',
                            style: GoogleFonts.inter(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 14.5,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showInfoSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 36),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFCBD5E1),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.infoCardBg,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.directions_run_rounded,
                    color: AppColors.primaryBlue,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  'How Step Tracker Works',
                  style: GoogleFonts.inter(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              'The IDF Activate step tracker monitors physical motion and walking strides using your device\'s accelerometer sensor.',
              style: GoogleFonts.inter(
                color: AppColors.textSecondary,
                fontSize: 13.5,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              '• Start & Pause: Pause saves your steps locally on your phone without sending them.\n'
              '• Submit Once: Tap Submit when you finish walking to send your final steps to History. After submitting once, the button is disabled.\n'
              '• Calibrate Sensitivity: Adjust the slider below to match your walking intensity.',
              style: GoogleFonts.inter(
                color: AppColors.textSecondary,
                fontSize: 13,
                height: 1.55,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        // final unlockedBadges = BadgeUtils.footstepBadges
        //     .where((b) => b.checkEarned(_controller.totalTodaySteps, _controller.goal))
        //     .length;

        return Scaffold(
          backgroundColor: AppColors.cardBackground,
          body: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            child: Column(
              children: [
                // 1. Brand Gradient Header (#006097 -> #017CC2)
                Container(
                  width: double.infinity,
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [AppColors.primaryDark, AppColors.primaryBlue],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                  child: SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 34),
                      child: Row(
                        children: [
                          IconButton(
                            icon: const Icon(
                              Icons.arrow_back_ios_new_rounded,
                              color: Colors.white,
                              size: 20,
                            ),
                            onPressed: () => Navigator.pop(context),
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              'Fitness Step Tracker',
                              style: GoogleFonts.inter(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Step Tracker History',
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
                                  .then((_) {
                                _controller.syncTodayStepsFromServer(
                                  programId: int.tryParse(widget.programId ?? ''),
                                );
                              });
                            },
                          ),
                          IconButton(
                            tooltip: 'How it works',
                            icon: const Icon(Icons.info_outline_rounded, color: Colors.white),
                            onPressed: () => _showInfoSheet(context),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                // 2. Overlapping Curved Main Body Container
                Transform.translate(
                  offset: const Offset(0, -20),
                  child: Container(
                    decoration: const BoxDecoration(
                      color: AppColors.cardBackground,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(28),
                      ),
                    ),
                    child: Column(
                      children: [
                        // Dial & Wave Card Container
                        Container(
                          width: double.infinity,
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.vertical(
                              top: Radius.circular(28),
                            ),
                            border: Border(
                              bottom: BorderSide(color: AppColors.border, width: 1),
                            ),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 26,
                          ),
                          child: Column(
                            children: [
                              // Circular Progress Ring
                              Stack(
                                alignment: Alignment.center,
                                children: [
                                  if (_controller.isTracking)
                                    AnimatedBuilder(
                                      animation: _pulseController,
                                      builder: (context, child) {
                                        final pulseSize =
                                            176 + (_pulseController.value * 24);
                                        final alpha = (24 -
                                                (_pulseController.value * 20))
                                            .round()
                                            .clamp(2, 255);
                                        return Container(
                                          width: pulseSize,
                                          height: pulseSize,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: AppColors.primaryBlue
                                                .withAlpha(alpha),
                                          ),
                                        );
                                      },
                                    ),
                                  SizedBox(
                                    width: 184,
                                    height: 184,
                                    child: CustomPaint(
                                      painter: _StepGoalDialPainter(
                                        progress: _controller
                                            .totalTodayProgressPercentage,
                                        primaryColor: AppColors.primaryDark,
                                        accentColor: const Color(0xFF0EA5E9),
                                      ),
                                    ),
                                  ),
                                  Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.directions_walk_rounded,
                                        size: 32,
                                        color: _controller.isTracking
                                            ? AppColors.primaryBlue
                                            : const Color(0xFF94A3B8),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        _controller.totalTodaySteps.toString(),
                                        style: GoogleFonts.inter(
                                          fontSize: 34,
                                          fontWeight: FontWeight.w800,
                                          color: AppColors.textPrimary,
                                          letterSpacing: -1,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      InkWell(
                                        onTap: () => _showEditTargetDialog(context),
                                        borderRadius: BorderRadius.circular(12),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFF8FAFC),
                                            borderRadius: BorderRadius.circular(12),
                                            border: Border.all(
                                              color: AppColors.border,
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                'Target: ${_controller.goal.toInt()}',
                                                style: GoogleFonts.inter(
                                                  fontSize: 12,
                                                  color: const Color(0xFF475569),
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                              const SizedBox(width: 4),
                                              const Icon(
                                                Icons.edit_rounded,
                                                size: 13,
                                                color: AppColors.primaryBlue,
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                      if (_controller.goal > 0) ...[
                                        const SizedBox(height: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: AppColors.infoCardBg,
                                            borderRadius:
                                                BorderRadius.circular(12),
                                          ),
                                          child: Text(
                                            '${(_controller.totalTodayProgressPercentage * 100).toStringAsFixed(1)}%',
                                            style: GoogleFonts.inter(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w700,
                                              color: AppColors.primaryBlue,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ],
                              ),
                              const SizedBox(height: 26),

                              // Real-time Motion Graph
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Row(
                                        children: [
                                          const Icon(
                                            Icons.waves_rounded,
                                            color: AppColors.primaryBlue,
                                            size: 18,
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            'Real-Time Sensor Motion Wave',
                                            style: GoogleFonts.inter(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w600,
                                              color: AppColors.textPrimary,
                                            ),
                                          ),
                                        ],
                                      ),
                                      if (_controller.isTracking)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: AppColors.errorBg,
                                            borderRadius:
                                                BorderRadius.circular(6),
                                          ),
                                          child: Row(
                                            children: [
                                              Container(
                                                width: 6,
                                                height: 6,
                                                decoration: const BoxDecoration(
                                                  shape: BoxShape.circle,
                                                  color: Color(0xFFDC2626),
                                                ),
                                              ),
                                              const SizedBox(width: 4),
                                              Text(
                                                'LIVE',
                                                style: GoogleFonts.inter(
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.w800,
                                                  color:
                                                      const Color(0xFFDC2626),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  Container(
                                    height: 92,
                                    width: double.infinity,
                                    decoration: BoxDecoration(
                                      color: AppColors.cardBackground,
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: AppColors.border,
                                      ),
                                    ),
                                    clipBehavior: Clip.antiAlias,
                                    child: CustomPaint(
                                      painter: _SensorWavePainter(
                                        magnitudes: _controller.recentMagnitudes,
                                        threshold: _controller.sensitivity,
                                        lineColor: AppColors.primaryBlue,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),

                        // Sensor Unavailable Warning Banner
                        if (!_controller.isSensorAvailable)
                          Container(
                            margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFFBEB),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: const Color(0xFFFDE68A),
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.sensors_off_rounded,
                                  color: Color(0xFFD97706),
                                  size: 20,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'Accelerometer sensor is inactive on this platform/emulator. Test on a physical device to stream live motion.',
                                    style: GoogleFonts.inter(
                                      fontSize: 12,
                                      height: 1.35,
                                      color: const Color(0xFF92400E),
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),

                        // Three Stat Cards (Distance, Calories, Active Time)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                          child: Row(
                            children: [
                              Expanded(
                                child: _StatCard(
                                  icon: Icons.directions_walk_rounded,
                                  value: _controller.totalTodayDistance
                                      .toStringAsFixed(2),
                                  unit: 'km',
                                  label: 'Distance',
                                  color: AppColors.primaryBlue,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: _StatCard(
                                  icon: Icons.local_fire_department_rounded,
                                  value:
                                      _controller.totalTodayCalories.toString(),
                                  unit: 'kcal',
                                  label: 'Calories',
                                  color: const Color(0xFFEA580C),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: _StatCard(
                                  icon: Icons.timer_outlined,
                                  value: _controller
                                      .totalTodayActiveDurationString,
                                  unit: '',
                                  label: 'Active Time',
                                  color: const Color(0xFF0D9488),
                                ),
                              ),
                            ],
                          ),
                        ),

                        // Daily Achievements Card (commented out)
                        // Padding(
                        //   padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                        //   child: Container(
                        //     padding: const EdgeInsets.all(16),
                        //     decoration: BoxDecoration(
                        //       color: Colors.white,
                        //       borderRadius: BorderRadius.circular(16),
                        //       border: Border.all(color: AppColors.border),
                        //     ),
                        //     child: Column(
                        //       crossAxisAlignment: CrossAxisAlignment.start,
                        //       children: [
                        //         Row(
                        //           mainAxisAlignment:
                        //               MainAxisAlignment.spaceBetween,
                        //           children: [
                        //             Row(
                        //               children: [
                        //                 const Icon(
                        //                   Icons.workspace_premium_rounded,
                        //                   color: AppColors.primaryBlue,
                        //                   size: 20,
                        //                 ),
                        //                 const SizedBox(width: 8),
                        //                 Text(
                        //                   'Daily Achievements',
                        //                   style: GoogleFonts.inter(
                        //                     fontSize: 15,
                        //                     fontWeight: FontWeight.w700,
                        //                     color: AppColors.textPrimary,
                        //                   ),
                        //                 ),
                        //               ],
                        //             ),
                        //             Container(
                        //               padding: const EdgeInsets.symmetric(
                        //                 horizontal: 8,
                        //                 vertical: 3,
                        //               ),
                        //               decoration: BoxDecoration(
                        //                 color: const Color(0xFFFEF3C7),
                        //                 borderRadius: BorderRadius.circular(10),
                        //               ),
                        //               child: Text(
                        //                 '$unlockedBadges / ${BadgeUtils.footstepBadges.length} Unlocked',
                        //                 style: GoogleFonts.inter(
                        //                   fontSize: 10.5,
                        //                   fontWeight: FontWeight.w700,
                        //                   color: const Color(0xFFB45309),
                        //                 ),
                        //               ),
                        //             ),
                        //           ],
                        //         ),
                        //       ],
                        //     ),
                        //   ),
                        // ),

                        // Error / Lock Status Banner
                        if (_controller.isEnrolled == false ||
                            _controller.isMobileDisabled ||
                            (_controller.lastSyncError != null &&
                                _controller.lastSyncError!.isNotEmpty))
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(14),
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
                                        : Icons.error_outline_rounded,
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
                                              : _controller.isAlreadySubmitted
                                                  ? 'Steps have already been submitted for this programme. Tracking & submit buttons are disabled.'
                                                  : _controller.isMobileDisabled
                                                      ? 'Mobile step submission is locked for this program.'
                                                      : _controller.lastSyncError!,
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
                          ),

                        // Tracking Controls Card
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                          child: Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: _buildTrackingControls(context),
                          ),
                        ),

                        // Calibration & Sensitivity Panel
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
                          child: Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.tune_rounded,
                                      color: AppColors.primaryBlue,
                                      size: 20,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      'Hand Motion Calibration',
                                      style: GoogleFonts.inter(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.textPrimary,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Adjust the sensitivity slider to match your physical arm swings or movement levels.',
                                  style: GoogleFonts.inter(
                                    fontSize: 12,
                                    color: const Color(0xFF64748B),
                                    height: 1.35,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Row(
                                  children: [
                                    Text(
                                      'Very Sensitive',
                                      style: GoogleFonts.inter(
                                        fontSize: 11,
                                        color: AppColors.primaryBlue,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const Spacer(),
                                    Text(
                                      'Threshold: ${_controller.sensitivity.toStringAsFixed(1)} m/s²',
                                      style: GoogleFonts.inter(
                                        fontSize: 11,
                                        color: AppColors.textSecondary,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const Spacer(),
                                    Text(
                                      'Firm Shakes',
                                      style: GoogleFonts.inter(
                                        fontSize: 11,
                                        color: const Color(0xFF0D9488),
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                                Slider(
                                  value: _controller.sensitivity,
                                  min: 1.5,
                                  max: 5.5,
                                  activeColor: AppColors.primaryBlue,
                                  inactiveColor: const Color(0xFFE2E8F0),
                                  onChanged: _controller.updateSensitivity,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildTrackingControls(BuildContext context) {
    final bool isLockedOrNotEnrolled =
        _controller.isEnrolled == false || _controller.isMobileDisabled;

    if (isLockedOrNotEnrolled) {
      final String disabledLabel = _controller.isEnrolled == false
          ? 'Enrollment Required'
          : _controller.isAlreadySubmitted
              ? 'Already Submitted'
              : 'Submission Disabled';

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ElevatedButton.icon(
            onPressed: null,
            style: ElevatedButton.styleFrom(
              elevation: 0,
              disabledBackgroundColor: const Color(0xFFE2E8F0),
              disabledForegroundColor: const Color(0xFF64748B),
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(30),
              ),
            ),
            icon: Icon(
              _controller.isAlreadySubmitted
                  ? Icons.check_circle_rounded
                  : Icons.lock_outline_rounded,
              size: 20,
            ),
            label: Text(
              disabledLabel,
              style: GoogleFonts.inter(
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            _controller.isEnrolled == false
                ? 'Enroll in this programme first to track and submit steps.'
                : 'Steps can only be submitted once per programme. Further submissions are disabled.',
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: 11.5,
              color: const Color(0xFF64748B),
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      );
    }

    final bool hasDraft = _controller.steps > 0 || _controller.activeSeconds > 0;

    if (_controller.isTracking || hasDraft) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!_controller.isTracking && hasDraft) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFFFFBEB),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFFDE68A)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.pause_circle_outline_rounded,
                    size: 16,
                    color: Color(0xFFD97706),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Paused • ${_controller.steps} steps saved locally (not submitted yet)',
                      style: GoogleFonts.inter(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF92400E),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    elevation: 0,
                    backgroundColor: _controller.isTracking
                        ? const Color(0xFFD97706)
                        : AppColors.primaryBlue,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(28),
                    ),
                  ),
                  onPressed: _controller.isSyncing
                      ? null
                      : () async {
                          if (_controller.isTracking) {
                            await _controller.pauseTracking();
                            if (context.mounted) {
                              _showPausedInfoPopup(context);
                            }
                          } else {
                            await _controller.startTracking();
                          }
                        },
                  icon: Icon(
                    _controller.isTracking
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded,
                    size: 20,
                  ),
                  label: Text(
                    _controller.isTracking ? 'Pause' : 'Resume',
                    style: GoogleFonts.inter(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    elevation: 0,
                    backgroundColor: const Color(0xFF16A34A),
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: const Color(0xFFBBF7D0),
                    disabledForegroundColor: const Color(0xFF166534),
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(28),
                    ),
                  ),
                  onPressed: _controller.isSyncing
                      ? null
                      : () {
                          if (_controller.steps <= 0) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Walk at least 1 step before submitting.',
                                ),
                                backgroundColor: Color(0xFFD97706),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                            return;
                          }
                          _showSubmitConfirmationPopup(context);
                        },
                  icon: _controller.isSyncing
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.send_rounded, size: 18),
                  label: Text(
                    _controller.isSyncing ? 'Sending...' : 'Submit',
                    style: GoogleFonts.inter(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                tooltip: 'Reset Session',
                style: IconButton.styleFrom(
                  backgroundColor: AppColors.errorBg,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(28),
                  ),
                  padding: const EdgeInsets.all(13),
                ),
                icon: const Icon(
                  Icons.refresh_rounded,
                  color: Color(0xFFDC2626),
                  size: 22,
                ),
                onPressed: _controller.isSyncing
                    ? null
                    : () => _showResetConfirmation(context),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'Pause saves steps locally without sending. Tap Submit when ready (one-time submission).',
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: 11.5,
              color: const Color(0xFF64748B),
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            elevation: 0,
            backgroundColor: AppColors.primaryBlue,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(30),
            ),
          ),
          onPressed: () => _controller.startTracking(),
          icon: const Icon(Icons.play_arrow_rounded, size: 22),
          label: Text(
            'Start Tracking',
            style: GoogleFonts.inter(
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.3,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'Pause keeps steps locally without sending. Only Submit sends steps (once per programme).',
          textAlign: TextAlign.center,
          style: GoogleFonts.inter(
            fontSize: 11.5,
            color: const Color(0xFF64748B),
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.icon,
    required this.value,
    required this.unit,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String value;
  final String unit;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: color.withAlpha(28),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 18),
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              if (unit.isNotEmpty) ...[
                const SizedBox(width: 2),
                Text(
                  unit,
                  style: GoogleFonts.inter(
                    fontSize: 10.5,
                    color: const Color(0xFF64748B),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: GoogleFonts.inter(
              fontSize: 11.5,
              color: const Color(0xFF64748B),
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _StepGoalDialPainter extends CustomPainter {
  final double progress;
  final Color primaryColor;
  final Color accentColor;

  _StepGoalDialPainter({
    required this.progress,
    required this.primaryColor,
    required this.accentColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const double strokeWidth = 10.0;
    final Offset center = Offset(size.width / 2, size.height / 2);
    final double radius = (size.width / 2) - (strokeWidth / 2);

    final Paint trackPaint = Paint()
      ..color = const Color(0xFFF1F5F9)
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke;

    final Paint progressPaint = Paint()
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    progressPaint.shader = SweepGradient(
      colors: [primaryColor, accentColor, primaryColor],
      stops: const [0.0, 0.5, 1.0],
      transform: const GradientRotation(-math.pi / 2),
    ).createShader(Rect.fromCircle(center: center, radius: radius));

    canvas.drawCircle(center, radius, trackPaint);

    if (progress > 0) {
      final double sweepAngle = 2 * math.pi * progress;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        sweepAngle,
        false,
        progressPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _StepGoalDialPainter oldDelegate) {
    return oldDelegate.progress != progress;
  }
}

class _SensorWavePainter extends CustomPainter {
  final List<double> magnitudes;
  final double threshold;
  final Color lineColor;

  _SensorWavePainter({
    required this.magnitudes,
    required this.threshold,
    required this.lineColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final int count = magnitudes.length > 1 ? magnitudes.length - 1 : 29;
    final double gridSpacing = size.width / count;

    final Paint gridPaint = Paint()
      ..color = const Color(0xFFE2E8F0)
      ..strokeWidth = 0.6;
    for (int i = 0; i <= count; i++) {
      final double x = i * gridSpacing;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }

    double mapMagnitudeToY(double val) {
      final double normalized = (val / 10.0).clamp(0.0, 1.0);
      return size.height - (normalized * size.height);
    }

    // Threshold dashed line
    final double thresholdY = mapMagnitudeToY(threshold);
    final Paint thresholdPaint = Paint()
      ..color = const Color(0xFF0D9488).withAlpha(180)
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;

    const double dashWidth = 5.0;
    const double dashSpace = 4.0;
    double currentX = 0;
    while (currentX < size.width) {
      canvas.drawLine(
        Offset(currentX, thresholdY),
        Offset(currentX + dashWidth, thresholdY),
        thresholdPaint,
      );
      currentX += dashWidth + dashSpace;
    }

    // Waveform path
    final Paint wavePaint = Paint()
      ..color = lineColor
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final Paint fillPaint = Paint()
      ..style = PaintingStyle.fill
      ..shader = LinearGradient(
        colors: [lineColor.withAlpha(55), lineColor.withAlpha(0)],
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
      ).createShader(Rect.fromLTRB(0, 0, size.width, size.height));

    final Path wavePath = Path();
    final Path fillPath = Path();

    if (magnitudes.isNotEmpty) {
      wavePath.moveTo(0, mapMagnitudeToY(magnitudes.first));
      fillPath.moveTo(0, size.height);
      fillPath.lineTo(0, mapMagnitudeToY(magnitudes.first));

      for (int i = 1; i < magnitudes.length; i++) {
        final double x = i * gridSpacing;
        final double y = mapMagnitudeToY(magnitudes[i]);
        wavePath.lineTo(x, y);
        fillPath.lineTo(x, y);
      }

      fillPath.lineTo((magnitudes.length - 1) * gridSpacing, size.height);
      fillPath.close();
    }

    canvas.drawPath(fillPath, fillPaint);
    canvas.drawPath(wavePath, wavePaint);

    if (magnitudes.isNotEmpty) {
      final double lastX = (magnitudes.length - 1) * gridSpacing;
      final double lastY = mapMagnitudeToY(magnitudes.last);

      canvas.drawCircle(
        Offset(lastX, lastY),
        4,
        Paint()..color = lineColor,
      );
      canvas.drawCircle(
        Offset(lastX, lastY),
        7,
        Paint()
          ..color = lineColor.withAlpha(100)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SensorWavePainter oldDelegate) => true;
}

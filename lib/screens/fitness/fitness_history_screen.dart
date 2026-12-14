import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/badge_utils.dart';
import '../../core/theme.dart';
import '../../providers/step_tracker_controller.dart';
import '../../services/api_config.dart';
import '../../services/footstep_service.dart';

class FitnessHistoryScreen extends StatefulWidget {
  final String? programId;

  const FitnessHistoryScreen({
    super.key,
    this.programId,
  });

  @override
  State<FitnessHistoryScreen> createState() => _FitnessHistoryScreenState();
}

class _FitnessHistoryScreenState extends State<FitnessHistoryScreen> {
  bool _isLoading = true;
  List<Map<String, dynamic>> _historyItems = [];
  String? _programTitle;
  ProgramHistoryLock? _programSummary;
  double _effectiveTarget = 6000.0;
  final Set<String> _expandedDates = {};

  DateTime _selectedDate = DateTime.now();
  bool _isFilterApplied = false;

  static const List<String> _fullMonths = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  static const List<String> _weekdays = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    if (mounted) {
      setState(() {
        _isLoading = true;
      });
    }

    try {
      List<Map<String, dynamic>> items = [];
      String? fetchedProgramTitle;
      ProgramHistoryLock? fetchedSummary;
      double resolvedGoal = StepTrackerController.instance.goal > 0
          ? StepTrackerController.instance.goal
          : 6000.0;

      try {
        final int? pid = int.tryParse(widget.programId ?? '');
        final ProgramHistoryResponse response =
            await FootstepService.getProgramHistory(
          programId: pid,
          limit: 50,
        );
        fetchedSummary = response.summary ?? response.submissionLock;
        final rawTitle = (response.program?['title'] ??
                response.program?['program_name'] ??
                '')
            .toString()
            .trim();
        if (rawTitle.isNotEmpty) {
          fetchedProgramTitle = rawTitle;
        }
        final dynamic rawProgTarget = response.program?['target_step'] ??
            response.program?['targetStep'] ??
            fetchedSummary?.targetStep;
        final double? progTarget = rawProgTarget is num
            ? rawProgTarget.toDouble()
            : double.tryParse(rawProgTarget?.toString() ?? '');
        final double defaultGoal = StepTrackerController.instance.goal > 0
            ? StepTrackerController.instance.goal
            : ((progTarget != null && progTarget > 0) ? progTarget : 6000.0);
        resolvedGoal = defaultGoal;

        items = response.items.map((map) {
          final String rawDate = (map['created_at'] ??
                  map['timestamp'] ??
                  map['createdAt'] ??
                  map['date'] ??
                  map['recorded_date'] ??
                  '')
              .toString();
          final String groupSource =
              (map['recorded_date'] ?? map['date'] ?? rawDate).toString();
          String dateStr = groupSource;
          if (dateStr.isNotEmpty) {
            try {
              final String formattedDate = dateStr.trim().replaceAll(' ', 'T');
              final DateTime parsed = DateTime.parse(formattedDate).toLocal();
              dateStr = _formatYyyyMmDd(parsed);
            } catch (_) {}
          } else {
            dateStr = _formatYyyyMmDd(DateTime.now());
          }

          double parseGoal(dynamic targetVal) {
            if (StepTrackerController.instance.goal > 0 &&
                widget.programId != null) {
              return StepTrackerController.instance.goal;
            }
            if (targetVal == null) return defaultGoal;
            if (targetVal is num) return targetVal.toDouble();
            return double.tryParse(targetVal.toString()) ?? defaultGoal;
          }

          int parseSteps(dynamic stepsVal) {
            if (stepsVal == null) return 0;
            if (stepsVal is num) return stepsVal.toInt();
            return int.tryParse(stepsVal.toString()) ?? 0;
          }

          double parseDistance(dynamic distanceVal) {
            if (distanceVal == null) return 0.0;
            if (distanceVal is num) return distanceVal.toDouble();
            return double.tryParse(distanceVal.toString()) ?? 0.0;
          }

          int parseCalories(dynamic caloriesVal) {
            if (caloriesVal == null) return 0;
            if (caloriesVal is num) return caloriesVal.toInt();
            return int.tryParse(caloriesVal.toString()) ?? 0;
          }

          double parseActiveMinutes(dynamic activeTimeVal) {
            if (activeTimeVal == null) return 0.0;
            if (activeTimeVal is num) return activeTimeVal.toDouble();
            return double.tryParse(activeTimeVal.toString()) ?? 0.0;
          }

          final int steps = parseSteps(
            map['walked_steps'] ?? map['walkedSteps'] ?? map['steps'],
          );
          final double distance = parseDistance(map['distance']);
          final int calories = parseCalories(map['calories']);
          final double activeMinutes = parseActiveMinutes(
            map['active_time'] ?? map['activeTime'] ?? map['activeMinutes'],
          );
          final double goal = parseGoal(
            map['target_step'] ?? map['targetStep'] ?? map['target'] ?? map['goal'],
          );
          final String rawDocUrl =
              (map['document_url'] ?? map['documentUrl'] ?? '').toString().trim();
          final String resolvedDocUrl = rawDocUrl.isNotEmpty
              ? ApiConfig.resolveMediaUrl(rawDocUrl)
              : '';
          final String docName =
              (map['document_name'] ?? map['documentName'] ?? '').toString().trim();
          final String progName = (map['program_name'] ??
                  map['program_title'] ??
                  map['title'] ??
                  response.program?['title'] ??
                  response.program?['program_name'] ??
                  '')
              .toString()
              .trim();

          return {
            'date': dateStr,
            'rawDate': rawDate,
            'steps': steps,
            'goal': goal,
            'distance': distance,
            'calories': calories,
            'activeSeconds': (activeMinutes * 60).round(),
            if (map['status'] != null) 'status': map['status'].toString(),
            if (map['source'] != null) 'source': map['source'].toString(),
            if (map['mode'] != null) 'mode': map['mode'].toString(),
            if (progName.isNotEmpty) 'program_name': progName,
            if (resolvedDocUrl.isNotEmpty) 'document_url': resolvedDocUrl,
            if (docName.isNotEmpty) 'document_name': docName,
          };
        }).toList();

        // Fallback synthetic log if server returns summary totals without item rows
        if (items.isEmpty &&
            fetchedSummary != null &&
            fetchedSummary.totalWalkedSteps > 0) {
          final rawSummaryDate = (fetchedSummary.lastSubmittedAt ?? '').trim();
          String summaryDateStr = _formatYyyyMmDd(DateTime.now());
          if (rawSummaryDate.isNotEmpty) {
            try {
              summaryDateStr = _formatYyyyMmDd(
                DateTime.parse(rawSummaryDate.replaceAll(' ', 'T')).toLocal(),
              );
            } catch (_) {}
          }
          items = [
            {
              'date': summaryDateStr,
              'rawDate': rawSummaryDate.isNotEmpty
                  ? rawSummaryDate
                  : DateTime.now().toIso8601String(),
              'steps': fetchedSummary.totalWalkedSteps,
              'goal': defaultGoal,
              'distance': fetchedSummary.totalDistance,
              'calories': fetchedSummary.totalCalories,
              'activeSeconds': (fetchedSummary.totalActiveTime * 60).round(),
              'source': ?fetchedSummary.submissionSource,
              'program_name': ?fetchedProgramTitle,
            },
          ];
        }
      } catch (apiError) {
        debugPrint(
          'Failed to load fitness history from server: $apiError. Falling back to local logs.',
        );
        final localLogs =
            await StepTrackerController.instance.getLocalHistoryLogs();
        final int? pid = int.tryParse(widget.programId ?? '');
        items = pid != null
            ? localLogs.where((m) {
                final rawPid = m['program_id'];
                if (rawPid == null) return false;
                return int.tryParse(rawPid.toString()) == pid;
              }).toList()
            : localLogs;
      }

      // Group items by date
      final Map<String, List<Map<String, dynamic>>> grouped = {};
      for (final Map<String, dynamic> item in items) {
        final String date = (item['date'] ?? '').toString();
        if (date.isNotEmpty) {
          grouped.putIfAbsent(date, () => []).add(item);
        }
      }

      final List<Map<String, dynamic>> dayGroups = [];
      grouped.forEach((date, logsList) {
        logsList.sort((a, b) {
          final String dateA = (a['rawDate'] ?? a['date'] ?? '').toString();
          final String dateB = (b['rawDate'] ?? b['date'] ?? '').toString();
          return dateB.compareTo(dateA);
        });

        int totalSteps = 0;
        double totalDistance = 0.0;
        int totalCalories = 0;
        int totalActiveSeconds = 0;
        double latestGoal = StepTrackerController.instance.goal > 0
            ? StepTrackerController.instance.goal
            : 6000.0;

        if (logsList.isNotEmpty) {
          latestGoal = (logsList.first['goal'] as num? ?? latestGoal).toDouble();
        }

        for (final log in logsList) {
          totalSteps += (log['steps'] as num? ?? 0).toInt();
          totalDistance += (log['distance'] as num? ?? 0.0).toDouble();
          totalCalories += (log['calories'] as num? ?? 0).toInt();
          totalActiveSeconds += (log['activeSeconds'] as num? ?? 0).toInt();
        }

        dayGroups.add({
          'date': date,
          'totalSteps': totalSteps,
          'goal': latestGoal,
          'totalDistance': totalDistance,
          'totalCalories': totalCalories,
          'totalActiveSeconds': totalActiveSeconds,
          'logs': logsList,
        });
      });

      dayGroups.sort((a, b) {
        final String dateA = (a['date'] ?? '').toString();
        final String dateB = (b['date'] ?? '').toString();
        return dateB.compareTo(dateA);
      });

      if (mounted) {
        setState(() {
          _historyItems = dayGroups;
          _programTitle = fetchedProgramTitle;
          _programSummary = fetchedSummary;
          _effectiveTarget = resolvedGoal;
          _isLoading = false;
          if (dayGroups.isNotEmpty && _expandedDates.isEmpty) {
            _expandedDates.add(dayGroups.first['date'].toString());
          }
        });
      }
    } catch (e) {
      debugPrint('Error loading fitness history: $e');
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  String _formatYyyyMmDd(DateTime dt) {
    return '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
  }

  String _formatCount(int count) {
    final s = count.toString();
    if (s.length <= 3) return s;
    final buf = StringBuffer();
    int mod = s.length % 3;
    if (mod == 0) mod = 3;
    for (int i = 0; i < s.length; i++) {
      if (i > 0 && i == mod) {
        buf.write(',');
        mod += 3;
      }
      buf.write(s[i]);
    }
    return buf.toString();
  }

  String _formatDate(String dateStr) {
    try {
      final DateTime parsed = DateTime.parse(dateStr.trim().replaceAll(' ', 'T')).toLocal();
      final monthName = _fullMonths[parsed.month - 1];
      if (dateStr.contains(':')) {
        return '${parsed.day} $monthName ${parsed.year}, ${_formatTimeOnly(parsed)}';
      }
      return '${parsed.day} $monthName ${parsed.year}';
    } catch (_) {
      return dateStr;
    }
  }

  String _formatTime(String dateStr) {
    try {
      final DateTime parsed = DateTime.parse(dateStr.trim().replaceAll(' ', 'T')).toLocal();
      return _formatTimeOnly(parsed);
    } catch (_) {
      return '';
    }
  }

  String _formatTimeOnly(DateTime dt) {
    final hour = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final minute = dt.minute.toString().padLeft(2, '0');
    final amPm = dt.hour >= 12 ? 'PM' : 'AM';
    return '${hour.toString().padLeft(2, '0')}:$minute $amPm';
  }

  String _formatFullFilterDate(DateTime dt) {
    final weekday = _weekdays[dt.weekday - 1];
    final monthName = _fullMonths[dt.month - 1];
    final dayStr = dt.day.toString().padLeft(2, '0');
    return '$weekday, $dayStr $monthName ${dt.year}';
  }

  Future<void> _openDatePicker(DateTime maxDate) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _isFilterApplied ? _selectedDate : maxDate,
      firstDate: DateTime(2020),
      lastDate: maxDate,
      builder: (BuildContext context, Widget? child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: AppColors.primaryBlue,
              onPrimary: Colors.white,
              onSurface: AppColors.textPrimary,
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null && mounted) {
      setState(() {
        _selectedDate = picked;
        _isFilterApplied = true;
      });
    }
  }

  String _formatDuration(int seconds) {
    final int hours = seconds ~/ 3600;
    final int minutes = (seconds % 3600) ~/ 60;
    final int secs = seconds % 60;
    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
    }
    return '${minutes.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final DateTime today = DateTime.now();
    final DateTime todayDateOnly = DateTime(today.year, today.month, today.day);

    final List<Map<String, dynamic>> filteredItems = _isFilterApplied
        ? _historyItems.where((Map<String, dynamic> item) {
            try {
              final DateTime dt = DateTime.parse(item['date'].toString());
              return dt.year == _selectedDate.year &&
                  dt.month == _selectedDate.month &&
                  dt.day == _selectedDate.day;
            } catch (_) {
              return false;
            }
          }).toList()
        : _historyItems;

    final bool showOverview = !_isFilterApplied &&
        !_isLoading &&
        (_historyItems.isNotEmpty ||
            (_programSummary != null && _programSummary!.totalWalkedSteps > 0));

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: AppColors.cardBackground,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeader(),
            _buildCalendarStrip(todayDateOnly: todayDateOnly),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _loadHistory,
                color: AppColors.primaryBlue,
                child: _isLoading
                    ? const Center(
                        child: CircularProgressIndicator(
                          color: AppColors.primaryBlue,
                        ),
                      )
                    : filteredItems.isEmpty
                        ? _buildEmptyState()
                        : ListView.builder(
                            physics: const AlwaysScrollableScrollPhysics(
                              parent: BouncingScrollPhysics(),
                            ),
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                            itemCount: filteredItems.length + (showOverview ? 1 : 0),
                            itemBuilder: (BuildContext context, int index) {
                              if (showOverview && index == 0) {
                                return _buildOverviewCard(filteredItems);
                              }
                              final itemIdx = showOverview ? index - 1 : index;
                              return _buildDayCard(filteredItems[itemIdx]);
                            },
                          ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOverviewCard(List<Map<String, dynamic>> dayGroups) {
    int sumSteps = 0;
    double sumDist = 0.0;
    int sumCal = 0;
    int sumSecs = 0;
    for (final g in dayGroups) {
      sumSteps += (g['totalSteps'] as num? ?? 0).toInt();
      sumDist += (g['totalDistance'] as num? ?? 0.0).toDouble();
      sumCal += (g['totalCalories'] as num? ?? 0).toInt();
      sumSecs += (g['totalActiveSeconds'] as num? ?? 0).toInt();
    }

    final int totalSteps = (_programSummary != null && _programSummary!.totalWalkedSteps > sumSteps)
        ? _programSummary!.totalWalkedSteps
        : sumSteps;
    final double totalDist = (_programSummary != null && _programSummary!.totalDistance > sumDist)
        ? _programSummary!.totalDistance
        : sumDist;
    final int totalCal = (_programSummary != null && _programSummary!.totalCalories > sumCal)
        ? _programSummary!.totalCalories
        : sumCal;
    final int totalSecs = (_programSummary != null &&
            (_programSummary!.totalActiveTime * 60).round() > sumSecs)
        ? (_programSummary!.totalActiveTime * 60).round()
        : sumSecs;

    final double goal = _effectiveTarget > 0 ? _effectiveTarget : 6000.0;
    final double pct = (totalSteps / goal).clamp(0.0, 1.0);
    final bool goalMet = totalSteps >= goal;
    final String source = (_programSummary?.submissionSource ?? '').trim().toUpperCase();

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.primaryDark, AppColors.primaryBlue],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryBlue.withAlpha(45),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  (_programTitle != null && _programTitle!.isNotEmpty)
                      ? _programTitle!
                      : 'Step Summary',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.white.withAlpha(35),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  goalMet
                      ? 'GOAL MET'
                      : (source.isNotEmpty ? 'SUBMITTED • $source' : 'RECORDED'),
                  style: GoogleFonts.inter(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                _formatCount(totalSteps),
                style: GoogleFonts.inter(
                  color: Colors.white,
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '/ ${_formatCount(goal.toInt())} steps',
                style: GoogleFonts.inter(
                  color: Colors.white.withAlpha(210),
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              Text(
                '${(pct * 100).toStringAsFixed(0)}%',
                style: GoogleFonts.inter(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: pct,
              minHeight: 7,
              backgroundColor: Colors.white.withAlpha(45),
              valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _buildOverviewMetric('DISTANCE', '${totalDist.toStringAsFixed(2)} km'),
              const SizedBox(width: 8),
              _buildOverviewMetric('CALORIES', '$totalCal kcal'),
              const SizedBox(width: 8),
              _buildOverviewMetric('ACTIVE TIME', _formatDuration(totalSecs)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildOverviewMetric(String label, String value) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white.withAlpha(28),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: GoogleFonts.inter(
                color: Colors.white.withAlpha(195),
                fontSize: 9,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.4,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                color: Colors.white,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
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
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
          child: Row(
            children: [
              Container(
                decoration: BoxDecoration(
                  color: Colors.white.withAlpha(32),
                  shape: BoxShape.circle,
                ),
                child: IconButton(
                  icon: const Icon(
                    Icons.arrow_back_ios_new_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
              const Spacer(),
              Text(
                'Step Tracker History',
                style: GoogleFonts.inter(
                  color: Colors.white,
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                ),
              ),
              const Spacer(),
              const SizedBox(width: 40),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCalendarStrip({required DateTime todayDateOnly}) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border, width: 1.1),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => _openDatePicker(todayDateOnly),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                const Icon(
                  Icons.calendar_today_outlined,
                  color: AppColors.primaryBlue,
                  size: 20,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _isFilterApplied
                            ? _formatFullFilterDate(_selectedDate)
                            : 'All logs shown',
                        style: GoogleFonts.inter(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _isFilterApplied
                            ? 'Tap to select another date'
                            : 'Tap to filter by specific date',
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          color: const Color(0xFF64748B),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                if (_isFilterApplied)
                  TextButton.icon(
                    onPressed: () {
                      setState(() {
                        _isFilterApplied = false;
                      });
                    },
                    icon: const Icon(Icons.close, size: 16),
                    label: Text(
                      'Clear',
                      style: GoogleFonts.inter(fontWeight: FontWeight.w600),
                    ),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.primaryBlue,
                    ),
                  )
                else
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: Color(0xFF94A3B8),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDayCard(Map<String, dynamic> item) {
    final int steps = (item['totalSteps'] as num? ?? 0).toInt();
    final double goal = (item['goal'] as num? ?? 6000.0).toDouble();
    final double distance = (item['totalDistance'] as num? ?? 0.0).toDouble();
    final int calories = (item['totalCalories'] as num? ?? 0).toInt();
    final int activeSeconds = (item['totalActiveSeconds'] as num? ?? 0).toInt();
    final List<Map<String, dynamic>> logs = List<Map<String, dynamic>>.from(
      item['logs'] as List? ?? [],
    );

    final double progress = goal > 0 ? (steps / goal).clamp(0.0, 1.0) : 0.0;
    final bool isGoalMet = goal > 0 && steps >= goal;

    final String dateKey = (item['date'] ?? '').toString();
    final bool isExpanded = _expandedDates.contains(dateKey);

    final earnedBadges = BadgeUtils.footstepBadges
        .where((badge) => badge.checkEarned(steps, goal))
        .toList();

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border, width: 1.1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(8),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () {
            setState(() {
              if (isExpanded) {
                _expandedDates.remove(dateKey);
              } else {
                _expandedDates.add(dateKey);
              }
            });
          },
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Status Badge & Date Row
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: isGoalMet
                            ? AppColors.successBg
                            : AppColors.infoCardBg,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            isGoalMet
                                ? Icons.check_circle_outline_rounded
                                : Icons.run_circle_outlined,
                            color: isGoalMet
                                ? const Color(0xFF16A34A)
                                : AppColors.primaryBlue,
                            size: 14,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            isGoalMet ? 'GOAL MET' : 'ACTIVE',
                            style: GoogleFonts.inter(
                              color: isGoalMet
                                  ? const Color(0xFF16A34A)
                                  : AppColors.primaryBlue,
                              fontWeight: FontWeight.w800,
                              fontSize: 10,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Row(
                      children: [
                        Text(
                          _formatDate(dateKey),
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          isExpanded
                              ? Icons.keyboard_arrow_up_rounded
                              : Icons.keyboard_arrow_down_rounded,
                          color: const Color(0xFF64748B),
                          size: 20,
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Steps & Progress Ring Row
                Row(
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'STEPS',
                          style: GoogleFonts.inter(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: const Color(0xFF64748B),
                            letterSpacing: 0.6,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Text(
                              _formatCount(steps),
                              style: GoogleFonts.inter(
                                fontSize: 24,
                                fontWeight: FontWeight.w800,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '/ ${_formatCount(goal.toInt())}',
                              style: GoogleFonts.inter(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF94A3B8),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const Spacer(),
                    SizedBox(
                      width: 60,
                      height: 60,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          CircularProgressIndicator(
                            value: progress,
                            backgroundColor: const Color(0xFFF1F5F9),
                            color: isGoalMet
                                ? const Color(0xFF16A34A)
                                : AppColors.primaryBlue,
                            strokeWidth: 5,
                          ),
                          Text(
                            progress == 0.0
                                ? '0%'
                                : progress >= 1.0
                                    ? '100%'
                                    : '${(progress * 100).toStringAsFixed(1)}%',
                            style: GoogleFonts.inter(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Neat 3-Column Metrics Row
                Row(
                  children: [
                    _buildMiniMetric(
                      'Distance',
                      '${distance.toStringAsFixed(2)} km',
                      Icons.straighten_rounded,
                      color: AppColors.primaryBlue,
                    ),
                    const SizedBox(width: 8),
                    _buildMiniMetric(
                      'Calories',
                      '${_formatCount(calories)} kcal',
                      Icons.local_fire_department_outlined,
                      color: const Color(0xFFEA580C),
                    ),
                    const SizedBox(width: 8),
                    _buildMiniMetric(
                      'Active Time',
                      _formatDuration(activeSeconds),
                      Icons.timer_outlined,
                      color: const Color(0xFF0D9488),
                    ),
                  ],
                ),

                // Earned Badges
                if (earnedBadges.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  const Divider(height: 1, color: AppColors.border),
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          'EARNED BADGES ($steps)',
                          style: GoogleFonts.inter(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            color: const Color(0xFF64748B),
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: earnedBadges.map((badge) {
                            return Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: badge.gradientColors,
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    badge.icon,
                                    color: Colors.white,
                                    size: 11,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    badge.name,
                                    style: GoogleFonts.inter(
                                      color: Colors.white,
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ],
                  ),
                ],

                // Expandable Individual Logs
                AnimatedSize(
                  duration: const Duration(milliseconds: 240),
                  curve: Curves.easeInOut,
                  child: isExpanded && logs.isNotEmpty
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 16),
                            const Divider(height: 1, color: AppColors.border),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                const Icon(
                                  Icons.list_alt_rounded,
                                  size: 14,
                                  color: Color(0xFF64748B),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  'INDIVIDUAL LOGS (${logs.length})',
                                  style: GoogleFonts.inter(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    color: const Color(0xFF64748B),
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            ListView.separated(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              padding: EdgeInsets.zero,
                              itemCount: logs.length,
                              separatorBuilder: (context, idx) =>
                                  const SizedBox(height: 8),
                              itemBuilder: (context, logIndex) {
                                final log = logs[logIndex];
                                final int lSteps =
                                    (log['steps'] as num? ?? 0).toInt();
                                final double lDist =
                                    (log['distance'] as num? ?? 0.0).toDouble();
                                final int lCals =
                                    (log['calories'] as num? ?? 0).toInt();
                                final int lSecs =
                                    (log['activeSeconds'] as num? ?? 0).toInt();
                                final String lRawDate =
                                    (log['rawDate'] ?? log['date'] ?? '')
                                        .toString();
                                final String timeStr = _formatTime(lRawDate);
                                final String logStatus =
                                    (log['status'] ?? '').toString().trim().toLowerCase();
                                final String logSource =
                                    (log['source'] ?? '').toString().trim().toLowerCase();
                                final bool isOfflineLog = logStatus == 'offline';
                                final String programName =
                                    (log['program_name'] ?? '').toString().trim();
                                final String documentUrl =
                                    (log['document_url'] ?? '').toString().trim();
                                final String documentName =
                                    (log['document_name'] ?? '').toString().trim();

                                return Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.cardBackground,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: AppColors.border),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Container(
                                            width: 4,
                                            height: 28,
                                            decoration: BoxDecoration(
                                              color: AppColors.primaryBlue,
                                              borderRadius:
                                                  BorderRadius.circular(2),
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          const Icon(
                                            Icons.directions_walk_rounded,
                                            size: 16,
                                            color: AppColors.primaryBlue,
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Wrap(
                                                  spacing: 6,
                                                  runSpacing: 4,
                                                  crossAxisAlignment:
                                                      WrapCrossAlignment.center,
                                                  children: [
                                                    Text(
                                                      '${_formatCount(lSteps)} steps',
                                                      style: GoogleFonts.inter(
                                                        fontWeight: FontWeight.w700,
                                                        fontSize: 13.5,
                                                        color: AppColors.textPrimary,
                                                      ),
                                                    ),
                                                    if (logStatus == 'online' ||
                                                        logStatus == 'offline')
                                                      Container(
                                                        padding: const EdgeInsets
                                                            .symmetric(
                                                          horizontal: 6,
                                                          vertical: 1.5,
                                                        ),
                                                        decoration: BoxDecoration(
                                                          color: isOfflineLog
                                                              ? const Color(
                                                                  0xFFFEF3C7)
                                                              : const Color(
                                                                  0xFFDCFCE7),
                                                          borderRadius:
                                                              BorderRadius
                                                                  .circular(6),
                                                        ),
                                                        child: Text(
                                                          isOfflineLog
                                                              ? 'Offline'
                                                              : 'Online',
                                                          style: GoogleFonts.inter(
                                                            fontSize: 9.5,
                                                            fontWeight:
                                                                FontWeight.w700,
                                                            color: isOfflineLog
                                                                ? const Color(
                                                                    0xFFB45309)
                                                                : const Color(
                                                                    0xFF15803D),
                                                          ),
                                                        ),
                                                      ),
                                                    if (logSource.isNotEmpty)
                                                      Container(
                                                        padding: const EdgeInsets
                                                            .symmetric(
                                                          horizontal: 6,
                                                          vertical: 1.5,
                                                        ),
                                                        decoration: BoxDecoration(
                                                          color: const Color(
                                                              0xFFE2E8F0),
                                                          borderRadius:
                                                              BorderRadius
                                                                  .circular(6),
                                                        ),
                                                        child: Text(
                                                          logSource == 'web'
                                                              ? 'Web'
                                                              : 'Mobile',
                                                          style: GoogleFonts.inter(
                                                            fontSize: 9.5,
                                                            fontWeight:
                                                                FontWeight.w700,
                                                            color: const Color(
                                                                0xFF475569),
                                                          ),
                                                        ),
                                                      ),
                                                  ],
                                                ),
                                                if (widget.programId == null &&
                                                    programName.isNotEmpty) ...[
                                                  const SizedBox(height: 2),
                                                  Text(
                                                    programName,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: GoogleFonts.inter(
                                                      fontSize: 11,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      color: AppColors
                                                          .primaryDark,
                                                    ),
                                                  ),
                                                ],
                                                const SizedBox(height: 2),
                                                Text(
                                                  '${lDist.toStringAsFixed(2)} km  •  $lCals kcal  •  ${_formatDuration(lSecs)}',
                                                  style: GoogleFonts.inter(
                                                    fontSize: 11,
                                                    color:
                                                        const Color(0xFF64748B),
                                                    fontWeight: FontWeight.w500,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          if (timeStr.isNotEmpty) ...[
                                            const SizedBox(width: 8),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 8,
                                                vertical: 4,
                                              ),
                                              decoration: BoxDecoration(
                                                color: AppColors.infoCardBg,
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                              ),
                                              child: Text(
                                                timeStr,
                                                style: GoogleFonts.inter(
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.w700,
                                                  color: AppColors.primaryBlue,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                      if (documentUrl.isNotEmpty) ...[
                                        const SizedBox(height: 8),
                                        Padding(
                                          padding:
                                              const EdgeInsets.only(left: 38),
                                          child: InkWell(
                                            borderRadius:
                                                BorderRadius.circular(8),
                                            onTap: () =>
                                                _openDocumentUrl(documentUrl),
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 8,
                                                vertical: 4,
                                              ),
                                              decoration: BoxDecoration(
                                                color: Colors.white,
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                                border: Border.all(
                                                  color: AppColors.border,
                                                ),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  const Icon(
                                                    Icons.description_outlined,
                                                    size: 13,
                                                    color:
                                                        AppColors.primaryBlue,
                                                  ),
                                                  const SizedBox(width: 5),
                                                  Flexible(
                                                    child: Text(
                                                      documentName.isNotEmpty
                                                          ? documentName
                                                          : 'View Document',
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: GoogleFonts.inter(
                                                        fontSize: 11,
                                                        fontWeight:
                                                            FontWeight.w600,
                                                        color: AppColors
                                                            .primaryBlue,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                );
                              },
                            ),
                          ],
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 72),
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.history_rounded,
                size: 68,
                color: Color(0xFFCBD5E1),
              ),
              const SizedBox(height: 12),
              Text(
                _isFilterApplied
                    ? 'No entries for this date'
                    : 'No step tracker history',
                style: GoogleFonts.inter(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _isFilterApplied
                    ? 'Try clearing the calendar filter to see all logs.'
                    : 'Start tracking steps to see your daily logs and badges here.',
                style: GoogleFonts.inter(
                  color: const Color(0xFF64748B),
                  fontSize: 13,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openDocumentUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not open document link.'),
          backgroundColor: Color(0xFFDC2626),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Widget _buildMiniMetric(
    String label,
    String value,
    IconData icon, {
    Color color = const Color(0xFF64748B),
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        decoration: BoxDecoration(
          color: AppColors.cardBackground,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 13, color: color),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    label.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF64748B),
                      letterSpacing: 0.4,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/date_time_utils.dart';
import '../../core/theme.dart';
import '../../models/application_item_model.dart';
import '../../models/certification_model.dart';
import '../../services/api_config.dart';
import '../../services/certification_service.dart';
import '../applications/renewal/renewal_wizard_screen.dart';
import 'certification_wizard_screen.dart';

class CertificationDetailsScreen extends StatefulWidget {
  final dynamic applicationId;
  final CertificationApplicationModel? application;
  final CertificateApplicationItem? certificateItem;

  const CertificationDetailsScreen({
    super.key,
    this.applicationId,
    this.application,
    this.certificateItem,
  });

  @override
  State<CertificationDetailsScreen> createState() =>
      _CertificationDetailsScreenState();
}

class _CertificationDetailsScreenState
    extends State<CertificationDetailsScreen> {
  CertificationApplicationDetail? _detail;
  bool _isLoading = true;
  String? _errorMessage;

  dynamic get _effectiveId {
    if (widget.applicationId != null) return widget.applicationId;
    if (widget.application?.id != null) return widget.application!.id;
    if (widget.application?.applicationId != null &&
        widget.application!.applicationId!.isNotEmpty) {
      return widget.application!.applicationId;
    }
    if (widget.certificateItem != null && widget.certificateItem!.id.isNotEmpty) {
      return widget.certificateItem!.id;
    }
    return 1;
  }

  @override
  void initState() {
    super.initState();
    _fetchApplicationDetail();
  }

  Future<void> _fetchApplicationDetail() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final detail =
          await CertificationService.getApplicationDetail(_effectiveId);

      if (mounted) {
        setState(() {
          _detail = detail;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('⚠️ [CERTIFICATION DETAILS] Load error: $e');
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Could not load details from server: $e';
        });
      }
    }
  }



  void _openOrViewMaterial(CertificationMaterialItem mat) {
    final rawUrl = mat.url.trim();
    if (rawUrl.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('File URL is not available')),
      );
      return;
    }

    final resolvedUrl = ApiConfig.resolveImageUrl(rawUrl) ?? rawUrl;
    final filename = mat.name.isNotEmpty ? mat.name : mat.title;

    final lowerName = filename.toLowerCase();
    final lowerUrl = resolvedUrl.toLowerCase();
    final isPdf = lowerName.endsWith('.pdf') || lowerUrl.endsWith('.pdf');
    final isDoc = lowerName.endsWith('.doc') ||
        lowerName.endsWith('.docx') ||
        lowerUrl.endsWith('.doc') ||
        lowerUrl.endsWith('.docx');

    // If PDF or Doc, directly open in browser / external viewer
    if (isPdf || isDoc) {
      _launchUrl(resolvedUrl);
      return;
    }

    final isImage = !isPdf &&
        !isDoc &&
        (lowerName.endsWith('.jpg') ||
            lowerName.endsWith('.jpeg') ||
            lowerName.endsWith('.png') ||
            lowerName.endsWith('.webp') ||
            lowerUrl.endsWith('.jpg') ||
            lowerUrl.endsWith('.jpeg') ||
            lowerUrl.endsWith('.png') ||
            lowerUrl.endsWith('.webp') ||
            mat.kind.toLowerCase() == 'photo');

    if (isImage) {
      showDialog(
        context: context,
        builder: (ctx) => Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      filename,
                      style: GoogleFonts.inter(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white, size: 26),
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.of(context).size.height * 0.65,
                  ),
                  color: Colors.black,
                  child: InteractiveViewer(
                    child: Image.network(
                      resolvedUrl,
                      fit: BoxFit.contain,
                      loadingBuilder: (context, child, loadingProgress) {
                        if (loadingProgress == null) return child;
                        return const Center(
                          child: Padding(
                            padding: EdgeInsets.all(32.0),
                            child: CircularProgressIndicator(color: Colors.white),
                          ),
                        );
                      },
                      errorBuilder: (context, error, stackTrace) => Container(
                        padding: const EdgeInsets.all(24),
                        color: Colors.white,
                        child: Text(
                          'Could not load image: $filename',
                          style: GoogleFonts.inter(color: Colors.black),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryBlue,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                icon: const Icon(Icons.open_in_new_rounded, size: 18),
                label: Text('Open in Browser', style: GoogleFonts.inter(fontWeight: FontWeight.w600)),
                onPressed: () => _launchUrl(resolvedUrl),
              ),
            ],
          ),
        ),
      );
      return;
    }

    _launchUrl(resolvedUrl);
  }

  Future<void> _launchUrl(String url) async {
    final resolvedUrl = ApiConfig.resolveImageUrl(url) ?? url;
    final uri = Uri.tryParse(resolvedUrl);
    if (uri != null) {
      try {
        final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
        if (!launched) {
          final inApp = await launchUrl(uri, mode: LaunchMode.inAppBrowserView);
          if (!inApp) {
            await launchUrl(uri, mode: LaunchMode.platformDefault);
          }
        }
        return;
      } catch (e) {
        debugPrint('⚠️ External application launch failed: $e. Trying in-app browser/default...');
        try {
          final inApp = await launchUrl(uri, mode: LaunchMode.inAppBrowserView);
          if (!inApp) {
            await launchUrl(uri, mode: LaunchMode.platformDefault);
          }
          return;
        } catch (_) {}
      }
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not open document URL: $resolvedUrl'),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: AppColors.textPrimary),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          'Application Details',
          style: GoogleFonts.inter(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: AppColors.primaryBlue),
            tooltip: 'Refresh',
            onPressed: _fetchApplicationDetail,
          ),
        ],
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: Color(0xFFE2E8F0)),
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: AppColors.primaryBlue))
          : _errorMessage != null && _detail == null
              ? _buildErrorView()
              : _buildContentView(),
    );
  }

  Widget _buildErrorView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline_rounded, size: 48, color: Color(0xFFEF4444)),
            const SizedBox(height: 14),
            Text(
              'Failed to load application dossier',
              style: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              _errorMessage ?? '',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(fontSize: 12.5, color: const Color(0xFF64748B)),
            ),
            const SizedBox(height: 18),
            ElevatedButton.icon(
              onPressed: _fetchApplicationDetail,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Try Again'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryBlue,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContentView() {
    final detail = _detail!;
    final inst = detail.institution;
    // ignore: unused_local_variable
    final isRejected = detail.status.toLowerCase().contains('reject') ||
        detail.displayStatus.toLowerCase().contains('reject') ||
        detail.reviewStatus.toLowerCase().contains('reject') ||
        detail.decision.toLowerCase().contains('reject');
    final isRenewable = detail.status.toLowerCase().contains('renew') ||
        detail.displayStatus.toLowerCase().contains('renew') ||
        (widget.certificateItem != null && widget.certificateItem!.isExpiredOrRenewable);

    return RefreshIndicator(
      onRefresh: _fetchApplicationDetail,
      color: AppColors.primaryBlue,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. Header Card (App No, Category, Status)
            _buildHeaderCard(detail),
            const SizedBox(height: 14),

            // 2. Institution Details Dossier Card
            if (inst != null) ...[
              _buildInstitutionDossierCard(inst),
              const SizedBox(height: 14),
            ],

            // 2b. Score Summary & Breakdown (from AI audit / evaluation)
            if (detail.scores != null) ...[
              _buildEvaluationScoresCard(detail.scores!),
              const SizedBox(height: 14),
            ],
            if (detail.sectionScores.isNotEmpty) ...[
              _buildSectionScoresCard(detail.sectionScores),
              const SizedBox(height: 14),
            ],
            if (detail.answers.isNotEmpty) ...[
              _buildSubmittedAnswersCard(detail.answers),
              const SizedBox(height: 14),
            ],

            // 3. Workflow Stage Timeline
            _buildTimelineCard(detail.timeline),
            const SizedBox(height: 14),

            // 5. Uploaded Evidence & Supporting Materials
            if (detail.materials.isNotEmpty || detail.supportingDocuments.isNotEmpty) ...[
              Builder(
                builder: (_) {
                  final regularEvidence = detail.materials
                      .where((m) => !m.isSupportingMaterial)
                      .toList();
                  final supportingDocs = detail.supportingDocuments.isNotEmpty
                      ? detail.supportingDocuments
                      : detail.materials
                          .where((m) => m.isSupportingMaterial)
                          .toList();

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (regularEvidence.isNotEmpty) ...[
                        _buildMaterialsCard(
                          regularEvidence,
                          cardTitle: 'Uploaded Evidence & Documents (${regularEvidence.length})',
                          cardIcon: Icons.folder_shared_rounded,
                        ),
                        const SizedBox(height: 14),
                      ],
                      if (supportingDocs.isNotEmpty) ...[
                        _buildMaterialsCard(
                          supportingDocs,
                          cardTitle: 'Supporting Materials (${supportingDocs.length})',
                          cardIcon: Icons.attach_file_rounded,
                        ),
                        const SizedBox(height: 14),
                      ],
                    ],
                  );
                },
              ),
            ],

            // 6. Reviewer / Admin Comment Box (if any)
            if (_hasComment(detail)) ...[
              _buildCommentsCard(detail),
              const SizedBox(height: 14),
            ],

            // 7. Actions (Renew if renewable, Resubmit if editable/rejected/changes required)
            if (isRenewable) ...[
              _buildRenewButton(detail),
              const SizedBox(height: 20),
            ] else if (detail.isEditableOrResubmittable) ...[
              _buildResubmitButton(detail),
              const SizedBox(height: 20),
            ],
            const SizedBox(height: 14),
          ],
        ),
      ),
    );
  }

  Widget _buildHeaderCard(CertificationApplicationDetail detail) {
    final statusLower = detail.status.toLowerCase();
    final reviewLower = detail.reviewStatus.toLowerCase();
    final displayLower = detail.displayStatus.toLowerCase();
    final decisionLower = detail.decision.toLowerCase();
    final certItemLower = widget.certificateItem?.status.toLowerCase() ?? '';

    final isApproved = statusLower == 'approved' ||
        displayLower == 'approved' ||
        reviewLower == 'approved' ||
        statusLower == 'certified' ||
        displayLower == 'certified' ||
        statusLower == 'active' ||
        displayLower == 'active';

    final isRejected = !isApproved &&
        (statusLower == 'rejected' ||
            reviewLower == 'rejected' ||
            displayLower == 'rejected' ||
            decisionLower == 'rejected' ||
            certItemLower == 'rejected');

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0), width: 1.1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(5),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: isRejected
                      ? const Color(0xFFFEE2E2)
                      : isApproved
                          ? const Color(0xFFDCFCE7)
                          : const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Center(
                  child: Text(
                    isRejected ? '❌' : (isApproved ? '🏅' : '⏳'),
                    style: const TextStyle(fontSize: 24),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      detail.applicationNo.isNotEmpty
                          ? detail.applicationNo
                          : detail.applicationId,
                      style: GoogleFonts.inter(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      detail.institution?.name ?? 'Institution Certification',
                      style: GoogleFonts.inter(
                        fontSize: 13,
                        color: const Color(0xFF64748B),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              _buildStatusPill(detail.displayStatus.isNotEmpty
                  ? detail.displayStatus
                  : (detail.status.isNotEmpty ? detail.status : 'In Review')),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(height: 1, color: Color(0xFFF1F5F9)),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _buildMetaItem(
                    'Review Stage',
                    _formatReviewStatus(detail.reviewStatus.isNotEmpty
                        ? detail.reviewStatus
                        : detail.status)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildMetaItem(
                    'Decision',
                    detail.decisionText ?? (detail.decision.isNotEmpty ? detail.decision : 'Pending')),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildMetaItem('Submitted', _formatDate(detail.submittedAt)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMetaItem(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFF94A3B8)),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.inter(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: const Color(0xFF1E293B),
          ),
        ),
      ],
    );
  }

  Widget _buildInstitutionDossierCard(CertificationInstitution inst) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.business_rounded, size: 18, color: AppColors.primaryBlue),
              const SizedBox(width: 8),
              Text(
                'Institution Details',
                style: GoogleFonts.inter(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF0F172A),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _buildInfoRow('Institution Name', inst.name),
          _buildInfoRow('Category', inst.category),
          _buildInfoRow('Address', inst.address),
          if (inst.country.isNotEmpty && inst.country != '—')
            _buildInfoRow('Country', inst.country),
          if (inst.region.isNotEmpty && inst.region != '—')
            _buildInfoRow('Region / State', inst.region),
          if (inst.city.isNotEmpty && inst.city != '—')
            _buildInfoRow('City', inst.city),
          if (inst.area.isNotEmpty && inst.area != '—')
            _buildInfoRow('Area', inst.area),
          if (inst.pincode.isNotEmpty && inst.pincode != '—')
            _buildInfoRow('Pincode / Postal Code', inst.pincode),
          if (inst.contactPerson.isNotEmpty)
            _buildInfoRow('Contact Person', inst.contactPerson),
          if (inst.contactEmail.isNotEmpty)
            _buildInfoRow('Email', inst.contactEmail),
          if (inst.contactPhone.isNotEmpty)
            _buildInfoRow('Phone', inst.contactPhone),
        ],
      ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    if (value.trim().isEmpty) return const SizedBox.shrink();
    final lowerLabel = label.toLowerCase();
    final isEmail = lowerLabel.contains('email') || (value.contains('@') && !value.contains(' '));
    final isPhone = lowerLabel.contains('phone');

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 115,
            child: Text(
              label,
              style: GoogleFonts.inter(
                fontSize: 12,
                color: const Color(0xFF64748B),
              ),
            ),
          ),
          Expanded(
            child: isEmail || isPhone
                ? InkWell(
                    onTap: () async {
                      if (isEmail) {
                        final uri = Uri(scheme: 'mailto', path: value.trim());
                        try {
                          await launchUrl(uri, mode: LaunchMode.externalApplication);
                        } catch (_) {
                          await launchUrl(uri, mode: LaunchMode.platformDefault);
                        }
                      } else if (isPhone) {
                        final uri = Uri(scheme: 'tel', path: value.trim());
                        try {
                          await launchUrl(uri, mode: LaunchMode.externalApplication);
                        } catch (_) {
                          await launchUrl(uri, mode: LaunchMode.platformDefault);
                        }
                      }
                    },
                    child: Text(
                      value,
                      style: GoogleFonts.inter(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primaryBlue,
                        decoration: TextDecoration.underline,
                      ),
                    ),
                  )
                : Text(
                    value,
                    style: GoogleFonts.inter(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF1E293B),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  List<CertificationTimelineStage> _resolveTimelineStages(
      List<CertificationTimelineStage> stages) {
    final status = _detail?.status.toLowerCase() ?? '';
    final dispStatus = _detail?.displayStatus.toLowerCase() ?? '';
    final revStatus = _detail?.reviewStatus.toLowerCase() ?? '';
    final decision = _detail?.decision.toLowerCase() ?? '';

    final isApproved = status == 'approved' ||
        status == 'active' ||
        status == 'certified' ||
        dispStatus == 'approved' ||
        dispStatus == 'active' ||
        dispStatus == 'certified' ||
        revStatus == 'approved' ||
        decision == 'approved';

    final isRejected = !isApproved &&
        (status.contains('reject') ||
            dispStatus.contains('reject') ||
            revStatus.contains('reject') ||
            decision.contains('reject') ||
            (widget.certificateItem?.status.toLowerCase().contains('reject') ?? false));

    final isChangesRequired = !isRejected &&
        (status.contains('change') ||
            dispStatus.contains('change') ||
            revStatus.contains('change') ||
            decision.contains('change') ||
            (_detail?.editable == true && !isApproved));

    final Map<String, CertificationTimelineStage> stageMap = {};
    for (final s in stages) {
      stageMap[s.stage.toLowerCase()] = s;
    }

    final submittedStage = stageMap['submitted'] ?? stageMap['submission'];
    final aiStage = stageMap['ai_validation'] ?? stageMap['ai_audit'] ?? stageMap['ai'];
    final manualStage = stageMap['manual_review'] ?? stageMap['review'] ?? stageMap['audit'];
    final certStage = stageMap['certificate'] ?? stageMap['cert'];

    final hasAiFailedCheck = _detail?.aiValidation.any((c) =>
        c.status.toLowerCase().contains('fail') ||
        c.status.toLowerCase().contains('reject')) ?? false;

    final isAiRejected = isRejected &&
        ((aiStage?.state.toLowerCase() == 'rejected') ||
            (aiStage?.state.toLowerCase() == 'failed') ||
            hasAiFailedCheck ||
            decision.contains('missing evidence') ||
            decision.contains('evidence'));

    final comment = _detail?.effectiveComment ??
        manualStage?.comment ??
        (isRejected
            ? 'Application did not meet the IDF Activate accreditation requirements.'
            : (isChangesRequired
                ? 'Auditor requested modifications before certification can be granted.'
                : null));

    final aiStageState = isRejected
        ? 'rejected'
        : (aiStage?.state.isNotEmpty == true
            ? aiStage!.state.toLowerCase()
            : (isApproved ? 'completed' : 'in_progress'));

    return [
      CertificationTimelineStage(
        stage: 'submitted',
        label: 'Submitted',
        state: 'completed',
        note: submittedStage?.note ?? 'Application submitted successfully',
        occurredAt: submittedStage?.occurredAt ?? _detail?.submittedAt,
      ),
      CertificationTimelineStage(
        stage: 'ai_validation',
        label: 'AI Audit',
        state: aiStageState,
        note: isRejected
            ? (aiStage?.note ?? 'AI audit rejected')
            : (aiStage?.note ?? (aiStageState == 'completed' ? 'AI automated checks completed' : 'AI audit in progress')),
        occurredAt: aiStage?.occurredAt ?? _detail?.submittedAt,
      ),
      CertificationTimelineStage(
        stage: 'manual_review',
        label: 'Manual Review',
        state: isApproved
            ? 'completed'
            : (isRejected
                ? (isAiRejected ? 'blocked' : 'rejected')
                : (isChangesRequired ? 'changes_required' : (manualStage?.state ?? 'in_progress'))),
        note: isApproved
            ? 'Manual review completed • Approved'
            : (isRejected
                ? (isAiRejected
                    ? 'Manual review not conducted • AI validation rejected'
                    : 'Manual review completed • Rejected')
                : (isChangesRequired
                    ? 'Auditor requested modifications'
                    : (manualStage?.note ?? 'Manual review in progress'))),
        comment: isAiRejected ? null : ((isRejected || isChangesRequired) ? comment : manualStage?.comment),
        occurredAt: isAiRejected ? null : (manualStage?.occurredAt ?? _detail?.decisionAt),
      ),
      CertificationTimelineStage(
        stage: 'certificate',
        label: 'Certificate',
        state: isApproved
            ? 'completed'
            : (isRejected || isChangesRequired ? 'blocked' : 'pending'),
        note: isApproved
            ? 'Certificate issued'
            : (isRejected
                ? 'Certificate not issued • Application rejected'
                : (isChangesRequired
                    ? 'Certificate not issued due to changes required'
                    : 'Certificate issuance pending completion of review')),
        occurredAt: (isApproved || isRejected) ? (_detail?.decisionAt ?? certStage?.occurredAt) : null,
      ),
    ];
  }

  Widget _buildEvaluationScoresCard(CertificationScoreSummary scores) {
    final bool passed = scores.passed;
    final percentVal = (scores.percent > 0)
        ? scores.percent
        : (scores.max > 0 ? (scores.total / scores.max * 100) : 0.0);
    final percentStr = percentVal.toStringAsFixed(1);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: passed ? const Color(0xFFBBF7D0) : const Color(0xFFE2E8F0),
          width: passed ? 1.4 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: passed
                ? const Color(0xFF10B981).withAlpha(12)
                : Colors.black.withAlpha(5),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.analytics_outlined,
                      color: AppColors.primaryBlue,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Evaluation Score',
                    style: GoogleFonts.inter(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF0F172A),
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: passed ? const Color(0xFFDCFCE7) : const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      passed ? Icons.check_circle : Icons.info_outline,
                      size: 13,
                      color: passed ? const Color(0xFF15803D) : const Color(0xFFB45309),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      passed ? 'Passed' : 'Needs Review',
                      style: GoogleFonts.inter(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: passed ? const Color(0xFF15803D) : const Color(0xFFB45309),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                '${scores.total}',
                style: GoogleFonts.inter(
                  fontSize: 32,
                  fontWeight: FontWeight.w800,
                  color: passed ? const Color(0xFF0F172A) : const Color(0xFFD97706),
                ),
              ),
              Text(
                ' / ${scores.max} pts',
                style: GoogleFonts.inter(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF64748B),
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$percentStr%',
                  style: GoogleFonts.inter(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primaryBlue,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: scores.max > 0 ? (scores.total / scores.max).clamp(0.0, 1.0) : 0.0,
              minHeight: 7,
              backgroundColor: const Color(0xFFE2E8F0),
              valueColor: AlwaysStoppedAnimation<Color>(
                passed ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
              ),
            ),
          ),
          if (scores.passScore != null) ...[
            const SizedBox(height: 8),
            Text(
              'Minimum passing score required: ${scores.passScore} pts',
              style: GoogleFonts.inter(
                fontSize: 12,
                color: const Color(0xFF64748B),
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSectionScoresCard(List<CertificationSectionScoreItem> sectionScores) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(5),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0FDF4),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.assessment_outlined,
                  color: Color(0xFF16A34A),
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                'Section Scores',
                style: GoogleFonts.inter(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF0F172A),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ...sectionScores.map((sec) {
            final double ratio = sec.maxScore > 0 ? (sec.score / sec.maxScore).clamp(0.0, 1.0) : 0.0;
            return Padding(
              padding: const EdgeInsets.only(bottom: 12.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          sec.name,
                          style: GoogleFonts.inter(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF1E293B),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '${sec.score} / ${sec.maxScore} pts',
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF0F172A),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: ratio,
                      minHeight: 6,
                      backgroundColor: const Color(0xFFE2E8F0),
                      valueColor: AlwaysStoppedAnimation<Color>(
                        ratio >= 0.8 ? const Color(0xFF10B981) : const Color(0xFF0284C7),
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildSubmittedAnswersCard(List<CertificationSubmittedAnswerItem> answers) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(5),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.question_answer_outlined,
                  color: AppColors.primaryBlue,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Submitted Responses',
                      style: GoogleFonts.inter(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF0F172A),
                      ),
                    ),
                    Text(
                      'Answers provided and score breakdown',
                      style: GoogleFonts.inter(
                        fontSize: 11.5,
                        color: const Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '${answers.length} Qs',
                  style: GoogleFonts.inter(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF475569),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ...answers.asMap().entries.map((entry) {
            final index = entry.key + 1;
            final item = entry.value;
            final bool isScored = item.maxScore > 0;
            final bool isFullScore = isScored && item.score >= item.maxScore;

            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: const Color(0xFFFAFAFC),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                            decoration: BoxDecoration(
                              color: AppColors.primaryBlue.withAlpha(25),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              'Q$index',
                              style: GoogleFonts.inter(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: AppColors.primaryBlue,
                              ),
                            ),
                          ),
                          if (item.sectionCode != null && item.sectionCode!.isNotEmpty) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                              decoration: BoxDecoration(
                                color: const Color(0xFFE2E8F0),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                item.sectionCode!,
                                style: GoogleFonts.inter(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xFF475569),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      if (isScored)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                          decoration: BoxDecoration(
                            color: isFullScore
                                ? const Color(0xFFDCFCE7)
                                : (item.score > 0 ? const Color(0xFFFEF3C7) : const Color(0xFFFEE2E2)),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                isFullScore ? Icons.check_circle : Icons.stars,
                                size: 12,
                                color: isFullScore
                                    ? const Color(0xFF16A34A)
                                    : (item.score > 0 ? const Color(0xFFD97706) : const Color(0xFFDC2626)),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                '${item.score} / ${item.maxScore} pts',
                                style: GoogleFonts.inter(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: isFullScore
                                      ? const Color(0xFF15803D)
                                      : (item.score > 0 ? const Color(0xFFB45309) : const Color(0xFFB91C1C)),
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            'Descriptive',
                            style: GoogleFonts.inter(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF64748B),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    item.questionText,
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF0F172A),
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.check_circle_outline,
                              size: 13,
                              color: Color(0xFF10B981),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              'Submitted Answer:',
                              style: GoogleFonts.inter(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          item.formattedAnswer,
                          style: GoogleFonts.inter(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF1E293B),
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildTimelineCard(List<CertificationTimelineStage> rawStages) {
    final effectiveStages = _resolveTimelineStages(rawStages);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.timeline_rounded, size: 18, color: AppColors.primaryBlue),
              const SizedBox(width: 8),
              Text(
                'Application Timeline',
                style: GoogleFonts.inter(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF0F172A),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ...effectiveStages.asMap().entries.map((entry) {
            final idx = entry.key;
            final stage = entry.value;
            final isLast = idx == effectiveStages.length - 1;
            return _buildTimelineStepItem(stage, isLast);
          }),
        ],
      ),
    );
  }

  Widget _buildTimelineStepItem(CertificationTimelineStage stage, bool isLast) {
    final state = stage.state.toLowerCase();
    final isCompleted = state == 'completed';
    final isInProgress = state == 'in_progress';
    final isStageChangesRequired = state == 'changes_required';
    final isStageRejected = state == 'rejected';
    final isStageBlocked = state == 'blocked';

    Color nodeColor = const Color(0xFFCBD5E1);
    Widget iconChild = Container(
      width: 8,
      height: 8,
      decoration: const BoxDecoration(
        color: Color(0xFF94A3B8),
        shape: BoxShape.circle,
      ),
    );

    if (isCompleted) {
      nodeColor = const Color(0xFF16A34A);
      iconChild = const Icon(Icons.check_rounded, size: 14, color: Colors.white);
    } else if (isStageChangesRequired) {
      nodeColor = const Color(0xFFEA580C);
      iconChild = const Icon(Icons.warning_amber_rounded, size: 14, color: Colors.white);
    } else if (isStageRejected) {
      nodeColor = const Color(0xFFDC2626);
      iconChild = const Icon(Icons.close_rounded, size: 14, color: Colors.white);
    } else if (isStageBlocked) {
      nodeColor = const Color(0xFF94A3B8);
      iconChild = const Icon(Icons.block_rounded, size: 13, color: Colors.white);
    } else if (isInProgress) {
      nodeColor = AppColors.primaryBlue;
      iconChild = Container(
        width: 8,
        height: 8,
        decoration: const BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
        ),
      );
    }

    Color lineColor = const Color(0xFFE2E8F0);
    if (isCompleted) {
      lineColor = const Color(0xFF86EFAC);
    } else if (isStageChangesRequired) {
      lineColor = const Color(0xFFFED7AA);
    } else if (isStageRejected) {
      lineColor = const Color(0xFFFECACA);
    }

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: nodeColor,
                  shape: BoxShape.circle,
                ),
                child: Center(child: iconChild),
              ),
              if (!isLast)
                Expanded(
                  child: Container(
                    width: 2,
                    color: lineColor,
                    margin: const EdgeInsets.symmetric(vertical: 3),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                stage.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.inter(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: isStageChangesRequired
                                      ? const Color(0xFFC2410C)
                                      : (isStageRejected || isStageBlocked
                                          ? const Color(0xFFDC2626)
                                          : (isInProgress
                                              ? AppColors.primaryBlue
                                              : (isCompleted
                                                  ? const Color(0xFF0F172A)
                                                  : const Color(0xFF64748B)))),
                                ),
                              ),
                            ),
                            if (isStageChangesRequired || isStageRejected) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                                decoration: BoxDecoration(
                                  color: isStageRejected
                                      ? const Color(0xFFFEE2E2)
                                      : const Color(0xFFFFEDD5),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: isStageRejected
                                        ? const Color(0xFFFECACA)
                                        : const Color(0xFFFDBA74),
                                  ),
                                ),
                                child: Text(
                                  isStageRejected ? 'Rejected' : 'Changes Required',
                                  style: GoogleFonts.inter(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: isStageRejected
                                        ? const Color(0xFFDC2626)
                                        : const Color(0xFFC2410C),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (stage.occurredAt != null) ...[
                        const SizedBox(width: 8),
                        Text(
                          _formatDate(stage.occurredAt),
                          style: GoogleFonts.inter(
                            fontSize: 11,
                            color: const Color(0xFF94A3B8),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (stage.note != null && stage.note!.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      stage.note!,
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        color: (isStageBlocked || isStageRejected)
                            ? const Color(0xFFDC2626)
                            : (isStageChangesRequired
                                ? const Color(0xFFC2410C)
                                : const Color(0xFF64748B)),
                        fontWeight: (isStageBlocked || isStageChangesRequired || isStageRejected)
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                    ),
                  ],
                  if ((isStageChangesRequired || isStageRejected) && stage.comment != null && stage.comment!.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: isStageRejected ? const Color(0xFFFEF2F2) : const Color(0xFFFFF7ED),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isStageRejected ? const Color(0xFFFECACA) : const Color(0xFFFDBA74),
                          width: 1,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                isStageRejected ? Icons.cancel_outlined : Icons.rate_review_outlined,
                                size: 13,
                                color: isStageRejected ? const Color(0xFFDC2626) : const Color(0xFFC2410C),
                              ),
                              const SizedBox(width: 5),
                              Text(
                                isStageRejected ? 'Auditor Rejection Reason:' : 'Auditor Notes / Action Required:',
                                style: GoogleFonts.inter(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: isStageRejected ? const Color(0xFFDC2626) : const Color(0xFFC2410C),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            stage.comment!,
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              height: 1.35,
                              color: isStageRejected ? const Color(0xFF991B1B) : const Color(0xFF9A3412),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (isStageBlocked) ...[
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF2F2),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: const Color(0xFFFECACA)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.block_rounded, size: 13, color: Color(0xFFDC2626)),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              stage.note ?? 'Certificate not issued',
                              style: GoogleFonts.inter(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFFDC2626),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (isCompleted && stage.stage == 'certificate') ...[
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF0FDF4),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: const Color(0xFFBBF7D0)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.verified_rounded, size: 13, color: Color(0xFF16A34A)),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              'Certificate issued successfully',
                              style: GoogleFonts.inter(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF16A34A),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }



  Widget _buildMaterialsCard(
    List<CertificationMaterialItem> materials, {
    String? cardTitle,
    IconData cardIcon = Icons.folder_shared_rounded,
  }) {
    if (materials.isEmpty) return const SizedBox.shrink();

    // Group materials by requirement title (case-insensitive)
    final Map<String, List<CertificationMaterialItem>> grouped = {};
    final Map<String, String> displayTitles = {};
    for (final m in materials) {
      final rawTitle = m.title.trim().isNotEmpty
          ? m.title.trim()
          : (m.name.trim().isNotEmpty ? m.name.trim() : 'Evidence Document');
      final normKey = rawTitle.toLowerCase();
      grouped.putIfAbsent(normKey, () => []).add(m);
      displayTitles.putIfAbsent(normKey, () => rawTitle);
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(cardIcon, size: 18, color: AppColors.primaryBlue),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  cardTitle ?? 'Uploaded Evidence & Documents (${materials.length})',
                  style: GoogleFonts.inter(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0F172A),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...grouped.entries.map((entry) {
            final title = displayTitles[entry.key] ?? entry.key;
            return _buildGroupedMaterialTile(title, entry.value);
          }),
        ],
      ),
    );
  }

  Widget _buildGroupedMaterialTile(String title, List<CertificationMaterialItem> items) {
    // If only 1 file for this requirement, show the standard single tile with the requirement name
    if (items.length == 1) {
      return _buildMaterialTile(items.first, displayTitle: title);
    }

    // If 2 or more files exist for this requirement, group them under a single title name
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Single Requirement Name Header
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: const Icon(Icons.collections_rounded, size: 18, color: Color(0xFF16A34A)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF1E293B),
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Text(
                    '${items.length} files',
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF64748B),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFFE2E8F0)),
          // All files listed under this single name
          ...items.asMap().entries.map((entry) {
            final idx = entry.key;
            final mat = entry.value;
            final isLast = idx == items.length - 1;
            return _buildSubFileRow(mat, isLast: isLast);
          }),
        ],
      ),
    );
  }

  Widget _buildSubFileRow(CertificationMaterialItem mat, {bool isLast = false}) {
    final isPdf = mat.name.toLowerCase().endsWith('.pdf') || mat.url.toLowerCase().endsWith('.pdf');
    final isDoc = mat.name.toLowerCase().endsWith('.doc') ||
        mat.name.toLowerCase().endsWith('.docx') ||
        mat.url.toLowerCase().endsWith('.doc') ||
        mat.url.toLowerCase().endsWith('.docx');
    final iconData = isPdf
        ? Icons.picture_as_pdf_rounded
        : (isDoc ? Icons.description_rounded : Icons.image_rounded);
    final iconColor = isPdf
        ? const Color(0xFFDC2626)
        : (isDoc ? const Color(0xFF2563EB) : const Color(0xFF16A34A));

    return Column(
      children: [
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: mat.url.isNotEmpty ? () => _openOrViewMaterial(mat) : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Icon(iconData, size: 16, color: iconColor),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          mat.name.isNotEmpty ? mat.name : 'Document file',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: const Color(0xFF334155),
                          ),
                        ),
                        if (mat.capturedAt != null && mat.capturedAt!.isNotEmpty)
                          Text(
                            mat.capturedAt!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.inter(
                              fontSize: 10,
                              color: const Color(0xFF94A3B8),
                            ),
                          ),
                        if (mat.isSupportingMaterial &&
                            (mat.siteType != null ||
                                (mat.locationAddress != null && mat.locationAddress!.isNotEmpty)))
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              [
                                if (mat.siteType != null)
                                  mat.siteType == 'non_on_site' ? 'Non On Site' : 'On Site',
                                if (mat.locationAddress != null && mat.locationAddress!.isNotEmpty)
                                  mat.locationAddress!,
                              ].join(' • '),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.inter(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: mat.siteType == 'non_on_site'
                                    ? const Color(0xFF475569)
                                    : const Color(0xFF15803D),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (mat.url.isNotEmpty)
                    IconButton(
                      icon: const Icon(Icons.open_in_new_rounded, size: 18, color: AppColors.primaryBlue),
                      tooltip: 'View Document',
                      constraints: const BoxConstraints(),
                      padding: const EdgeInsets.all(4),
                      onPressed: () => _openOrViewMaterial(mat),
                    ),
                ],
              ),
            ),
          ),
        ),
        if (!isLast) const Divider(height: 1, indent: 12, endIndent: 12, color: Color(0xFFF1F5F9)),
      ],
    );
  }

  Widget _buildMaterialTile(CertificationMaterialItem mat, {String? displayTitle}) {
    final titleText = (displayTitle != null && displayTitle.isNotEmpty)
        ? displayTitle
        : (mat.title.isNotEmpty ? mat.title : mat.name);
    final isPdf = mat.name.toLowerCase().endsWith('.pdf') || mat.url.toLowerCase().endsWith('.pdf');
    final isDoc = mat.name.toLowerCase().endsWith('.doc') ||
        mat.name.toLowerCase().endsWith('.docx') ||
        mat.url.toLowerCase().endsWith('.doc') ||
        mat.url.toLowerCase().endsWith('.docx');
    final iconData = isPdf
        ? Icons.picture_as_pdf_rounded
        : (isDoc ? Icons.description_rounded : Icons.image_rounded);
    final iconColor = isPdf
        ? const Color(0xFFDC2626)
        : (isDoc ? const Color(0xFF2563EB) : const Color(0xFF16A34A));

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: mat.url.isNotEmpty ? () => _openOrViewMaterial(mat) : null,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(iconData, size: 20, color: iconColor),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        titleText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF1E293B),
                        ),
                      ),
                      Text(
                        mat.name.isNotEmpty ? mat.name : 'Tap to view',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          color: const Color(0xFF64748B),
                        ),
                      ),
                      if (mat.isSupportingMaterial &&
                          (mat.siteType != null ||
                              (mat.locationAddress != null && mat.locationAddress!.isNotEmpty)))
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            [
                              if (mat.siteType != null)
                                mat.siteType == 'non_on_site' ? 'Non On Site' : 'On Site',
                              if (mat.locationAddress != null && mat.locationAddress!.isNotEmpty)
                                mat.locationAddress!,
                            ].join(' • '),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.inter(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: mat.siteType == 'non_on_site'
                                  ? const Color(0xFF475569)
                                  : const Color(0xFF15803D),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (mat.url.isNotEmpty)
                  IconButton(
                    icon: const Icon(Icons.open_in_new_rounded, size: 18, color: AppColors.primaryBlue),
                    tooltip: 'View Document',
                    onPressed: () => _openOrViewMaterial(mat),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCommentsCard(CertificationApplicationDetail detail) {
    final isRejected = detail.status.toLowerCase().contains('reject') ||
        detail.reviewStatus.toLowerCase().contains('reject') ||
        detail.displayStatus.toLowerCase().contains('reject') ||
        detail.decision.toLowerCase().contains('reject');

    final comment = detail.effectiveComment ??
        (isRejected
            ? 'Application did not meet the IDF Activate accreditation requirements.'
            : '');

    if (comment.isEmpty) return const SizedBox.shrink();

    final bg = isRejected ? const Color(0xFFFEF2F2) : const Color(0xFFFFFBEB);
    final border = isRejected ? const Color(0xFFFECACA) : const Color(0xFFFDE68A);
    final titleColor = isRejected ? const Color(0xFF991B1B) : const Color(0xFF92400E);
    final textColor = isRejected ? const Color(0xFF7F1D1D) : const Color(0xFF78350F);
    final title = isRejected ? 'Auditor Rejection Reason' : 'Reviewer / Auditor Feedback';
    final icon = isRejected ? '❌' : '📝';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(icon, style: const TextStyle(fontSize: 16)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: titleColor,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  comment,
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: textColor,
                    height: 1.35,
                  ),
                ),
                if (detail.isEditableOrResubmittable) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    height: 40,
                    child: OutlinedButton.icon(
                      onPressed: () {
                        final appId = detail.editApplicationId;
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => CertificationWizardScreen(
                              applicationId: appId,
                              initialModel: detail.rawJson != null
                                  ? CertificationApplicationModel.fromApplicationJson(detail.rawJson!)
                                  : CertificationApplicationModel(
                                      id: detail.id,
                                      applicationId: detail.applicationId,
                                      applicationNo: detail.applicationNo,
                                      institutionName: detail.institution?.name ?? '',
                                      institutionTypeTitle: detail.institution?.category ?? '',
                                      address: (detail.institution?.address != null && detail.institution!.address.isNotEmpty)
                                          ? detail.institution!.address
                                          : (widget.certificateItem?.address ?? ''),
                                      country: (detail.institution?.country != null && detail.institution!.country.isNotEmpty)
                                          ? detail.institution!.country
                                          : (widget.certificateItem?.country ?? ''),
                                      regionState: (detail.institution?.region != null && detail.institution!.region.isNotEmpty)
                                          ? detail.institution!.region
                                          : (widget.certificateItem?.region ?? ''),
                                      city: (detail.institution?.city != null && detail.institution!.city.isNotEmpty)
                                          ? detail.institution!.city
                                          : (widget.certificateItem?.city ?? ''),
                                      pincode: (detail.institution?.pincode != null && detail.institution!.pincode.isNotEmpty)
                                          ? detail.institution!.pincode
                                          : (widget.certificateItem?.pincode ?? ''),
                                      contactPerson: detail.institution?.contactPerson ?? '',
                                      contactEmail: detail.institution?.contactEmail ?? '',
                                      contactPhone: detail.institution?.contactPhone ?? '',
                                      status: detail.status,
                                    ),
                            ),
                          ),
                        ).then((_) => _fetchApplicationDetail());
                      },
                      icon: const Icon(Icons.edit_note_rounded, size: 18, color: Color(0xFFDC2626)),
                      label: Text(
                        'Edit & Resubmit Application',
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFFDC2626),
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: Color(0xFFFCA5A5), width: 1.2),
                        backgroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResubmitButton(CertificationApplicationDetail detail) {
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: ElevatedButton.icon(
        onPressed: () {
          final appId = detail.editApplicationId;
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => CertificationWizardScreen(
                applicationId: appId,
                initialModel: detail.rawJson != null
                    ? CertificationApplicationModel.fromApplicationJson(detail.rawJson!)
                    : CertificationApplicationModel(
                        id: detail.id,
                        applicationId: detail.applicationId,
                        applicationNo: detail.applicationNo,
                        institutionName: detail.institution?.name ?? '',
                        institutionTypeTitle: detail.institution?.category ?? '',
                        address: (detail.institution?.address != null && detail.institution!.address.isNotEmpty)
                            ? detail.institution!.address
                            : (widget.certificateItem?.address ?? ''),
                        country: (detail.institution?.country != null && detail.institution!.country.isNotEmpty)
                            ? detail.institution!.country
                            : (widget.certificateItem?.country ?? ''),
                        regionState: (detail.institution?.region != null && detail.institution!.region.isNotEmpty)
                            ? detail.institution!.region
                            : (widget.certificateItem?.region ?? ''),
                        city: (detail.institution?.city != null && detail.institution!.city.isNotEmpty)
                            ? detail.institution!.city
                            : (widget.certificateItem?.city ?? ''),
                        pincode: (detail.institution?.pincode != null && detail.institution!.pincode.isNotEmpty)
                            ? detail.institution!.pincode
                            : (widget.certificateItem?.pincode ?? ''),
                        contactPerson: detail.institution?.contactPerson ?? '',
                        contactEmail: detail.institution?.contactEmail ?? '',
                        contactPhone: detail.institution?.contactPhone ?? '',
                        status: detail.status,
                      ),
              ),
            ),
          ).then((_) => _fetchApplicationDetail());
        },
        icon: const Icon(Icons.refresh_rounded, size: 20),
        label: Text(
          'Edit & Resubmit Application',
          style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w700),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primaryBlue,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          elevation: 1,
        ),
      ),
    );
  }

  Widget _buildRenewButton(CertificationApplicationDetail detail) {
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: ElevatedButton.icon(
        onPressed: () {
          final baseItem = widget.certificateItem;
          final inst = detail.institution;
          final certItem = CertificateApplicationItem(
            id: detail.id.toString(),
            institutionName: (inst != null && inst.name.isNotEmpty)
                ? inst.name
                : (baseItem?.institutionName ?? ''),
            institutionType: (inst != null && inst.category.isNotEmpty)
                ? inst.category
                : (baseItem?.institutionType ?? ''),
            certificateId: detail.applicationNo.isNotEmpty
                ? detail.applicationNo
                : (baseItem?.certificateId ?? ''),
            applicationNo: detail.applicationNo.isNotEmpty
                ? detail.applicationNo
                : (baseItem?.applicationNo ?? ''),
            issuedDate: detail.submittedAt ?? (baseItem?.issuedDate ?? ''),
            expiresDate: baseItem?.expiresDate ?? '',
            status: detail.status,
            reviewStatus: detail.reviewStatus,
            displayStatus: detail.displayStatus,
            score: baseItem?.score ?? (detail.scores != null ? '${detail.scores!.total}/${detail.scores!.max}' : ''),
            canRenew: true,
            address: (inst != null && inst.address.isNotEmpty)
                ? inst.address
                : (baseItem?.address ?? ''),
            country: (inst != null && inst.country.isNotEmpty)
                ? inst.country
                : (baseItem?.country ?? ''),
            region: (inst != null && inst.region.isNotEmpty)
                ? inst.region
                : (baseItem?.region ?? ''),
            city: (inst != null && inst.city.isNotEmpty)
                ? inst.city
                : (baseItem?.city ?? ''),
            area: (inst != null && inst.area.isNotEmpty)
                ? inst.area
                : (baseItem?.area ?? ''),
            pincode: (inst != null && inst.pincode.isNotEmpty)
                ? inst.pincode
                : (baseItem?.pincode ?? ''),
            rawJson: detail.rawJson ?? baseItem?.rawJson,
          );
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => RenewalWizardScreen(certificate: certItem),
            ),
          );
        },
        icon: const Icon(Icons.autorenew_rounded, size: 20),
        label: Text(
          'Renew Certificate',
          style: GoogleFonts.inter(fontSize: 14.5, fontWeight: FontWeight.w700),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFFEA580C),
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
    );
  }

  Widget _buildStatusPill(String status) {
    final formatted = _formatReviewStatus(status);
    final lower = formatted.toLowerCase();
    Color bg = const Color(0xFFE0F2FE);
    Color fg = const Color(0xFF0284C7);

    if (lower == 'approved' || lower == 'active' || lower == 'certified') {
      bg = const Color(0xFFDCFCE7);
      fg = const Color(0xFF15803D);
    } else if (lower.contains('ai audit') || lower == 'ai_audit') {
      bg = const Color(0xFFEFF6FF);
      fg = const Color(0xFF2563EB);
    } else if (lower.contains('review') || lower.contains('manual') || lower == 'under_review') {
      bg = const Color(0xFFFEF3C7);
      fg = const Color(0xFFD97706);
    } else if (lower.contains('renew')) {
      bg = const Color(0xFFFFF7ED);
      fg = const Color(0xFFEA580C);
    } else if (lower.contains('changes')) {
      bg = const Color(0xFFFFF7ED);
      fg = const Color(0xFFC2410C);
    } else if (lower.contains('reject')) {
      bg = const Color(0xFFFEE2E2);
      fg = const Color(0xFFDC2626);
    } else if (lower == 'expired') {
      bg = const Color(0xFFF1F5F9);
      fg = const Color(0xFF64748B);
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        formatted,
        style: GoogleFonts.inter(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }

  bool _hasComment(CertificationApplicationDetail detail) {
    if (detail.status.toLowerCase().contains('reject') ||
        detail.reviewStatus.toLowerCase().contains('reject') ||
        detail.displayStatus.toLowerCase().contains('reject') ||
        detail.decision.toLowerCase().contains('reject')) {
      return true;
    }
    return (detail.aiValidationComment != null && detail.aiValidationComment!.isNotEmpty) ||
        (detail.reviewerComment != null && detail.reviewerComment!.isNotEmpty) ||
        (detail.adminComment != null && detail.adminComment!.isNotEmpty);
  }

  String _formatReviewStatus(String reviewStatus) {
    final lower = reviewStatus.trim().toLowerCase();
    switch (lower) {
      case 'submitted':
        return 'Submitted';
      case 'ai_audit':
      case 'ai audit':
      case 'ai audit in progress':
      case 'ai_audit_in_progress':
        return 'AI Audit In Progress';
      case 'in review':
      case 'in_review':
      case 'under_review':
        return 'In Review';
      case 'manual_review':
      case 'manual review':
        return 'Manual Review';
      case 'approved':
      case 'certified':
      case 'active':
        return 'Approved';
      case 'scoring':
        return 'Scoring';
      case 'rejected':
        return 'Rejected';
      case 'changes_required':
      case 'changes required':
        return 'Changes Required';
      case 'expired':
        return 'Expired';
      case 'renew certificate':
        return 'Renew Certificate';
      default:
        if (reviewStatus.trim().isEmpty) return 'In Review';
        return reviewStatus.replaceAll('_', ' ').split(' ').map((word) {
          if (word.isEmpty) return '';
          return word[0].toUpperCase() + word.substring(1).toLowerCase();
        }).join(' ');
    }
  }

  String _formatDate(String? raw) {
    return DateTimeUtils.formatDateTime(raw);
  }
}

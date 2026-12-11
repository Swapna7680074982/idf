import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/theme.dart';
import '../../../core/capitalization_formatter.dart';
import '../../../models/application_item_model.dart';
import '../../../models/certification_model.dart';
import '../../../data/countries_data.dart';
import '../../../models/meta_models.dart';
import '../../../services/api_client.dart';
import '../../../services/certification_service.dart';
import '../../../services/location_photo_service.dart';
import '../../../widgets/country_phone_input_field.dart';
import '../../../core/validators.dart';
import '../../certification/certification_wizard_screen.dart';
import '../../certification/widgets/dynamic_question_tile.dart';
import '../../certification/widgets/evidence_upload_tile.dart';
import '../../certification/widgets/supporting_material_sheet.dart';
import 'renewal_submitted_screen.dart';

class RenewalWizardScreen extends StatefulWidget {
  final CertificateApplicationItem certificate;

  const RenewalWizardScreen({
    super.key,
    required this.certificate,
  });

  @override
  State<RenewalWizardScreen> createState() => _RenewalWizardScreenState();
}

class _RenewalWizardScreenState extends State<RenewalWizardScreen> {
  int _currentStep = 1; // 1: Institution, 2: Questionnaire, 3: Evidence, 4: Supporting Documents, 5: Review
  bool _isLoading = true;
  bool _isSubmitting = false;
  bool _supportingValidationAttempted = false;
  late CertificationApplicationModel _model;
  final List<Map<String, dynamic>> _uploadedEvidence = [];

  @override
  void initState() {
    super.initState();
    _model = CertificationApplicationModel.prefilledForCertificate(widget.certificate);
    _loadRealData();
  }

  Future<void> _loadRealData() async {
    final candidateIds = [
      if (widget.certificate.id.isNotEmpty) widget.certificate.id,
      if (widget.certificate.effectiveCertificateId.isNotEmpty &&
          widget.certificate.effectiveCertificateId != widget.certificate.id)
        widget.certificate.effectiveCertificateId,
      if (widget.certificate.certificateRecordId != null &&
          widget.certificate.certificateRecordId!.isNotEmpty &&
          widget.certificate.certificateRecordId != widget.certificate.id)
        widget.certificate.certificateRecordId!,
      if (widget.certificate.applicationNo.isNotEmpty &&
          widget.certificate.applicationNo != widget.certificate.id)
        widget.certificate.applicationNo,
      if (widget.certificate.certificateId.isNotEmpty &&
          widget.certificate.certificateId != widget.certificate.id)
        widget.certificate.certificateId,
    ];

    if (candidateIds.isEmpty) {
      if (mounted) setState(() => _isLoading = false);
      return;
    }

    try {
      CertificationApplicationModel? resolvedModel;
      String? successfulId;

      for (final cid in candidateIds) {
        try {
          final model = await CertificationService.getApplicationModelForEdit(cid);
          if (resolvedModel == null || (resolvedModel.questionAnswers.isEmpty && model.questionAnswers.isNotEmpty)) {
            resolvedModel = model;
            successfulId = cid;
          }
          if (model.questionAnswers.isNotEmpty) {
            break;
          }
        } catch (e) {
          debugPrint('Notice candidate renewal ID $cid: $e');
        }
      }

      final fullModel = resolvedModel ?? _model;

      // Merge answers, details, and institution fields from rawJson if present
      if (widget.certificate.rawJson != null) {
        try {
          final rawBase = CertificationApplicationModel.fromApplicationJson(widget.certificate.rawJson!);
          rawBase.questionAnswers.forEach((k, v) {
            fullModel.questionAnswers.putIfAbsent(k, () => v);
          });
          if (fullModel.institutionName.isEmpty && rawBase.institutionName.isNotEmpty) {
            fullModel.institutionName = rawBase.institutionName;
          }
          if (fullModel.contactPerson.isEmpty && rawBase.contactPerson.isNotEmpty) {
            fullModel.contactPerson = rawBase.contactPerson;
          }
          if (fullModel.contactEmail.isEmpty && rawBase.contactEmail.isNotEmpty) {
            fullModel.contactEmail = rawBase.contactEmail;
          }
          if (fullModel.contactPhone.isEmpty && rawBase.contactPhone.isNotEmpty) {
            fullModel.contactPhone = rawBase.contactPhone;
          }
          if (fullModel.address.isEmpty && rawBase.address.isNotEmpty) {
            fullModel.address = rawBase.address;
          }
          if (fullModel.pincode.isEmpty && rawBase.pincode.isNotEmpty) {
            fullModel.pincode = rawBase.pincode;
          }
          if (fullModel.city.isEmpty && rawBase.city.isNotEmpty) {
            fullModel.city = rawBase.city;
          }
          if (fullModel.evidenceItems.isEmpty && rawBase.evidenceItems.isNotEmpty) {
            fullModel.evidenceItems.addAll(rawBase.evidenceItems);
          }
        } catch (_) {}
      }

      final targetId = successfulId ?? candidateIds.first;

      // If categoryConfig is null or sections empty, resolve categoryConfig by category name or id
      if (fullModel.categoryConfig == null || fullModel.categoryConfig!.sections.isEmpty) {
        try {
          final cats = await CertificationService.getCategories();
          final typeName = widget.certificate.institutionType.trim().toLowerCase();
          final modelTypeName = fullModel.institutionTypeTitle.trim().toLowerCase();

          final match = cats.firstWhere(
            (c) =>
                c.name.trim().toLowerCase() == typeName ||
                c.name.trim().toLowerCase() == modelTypeName,
            orElse: () => cats.first,
          );

          final config = await CertificationService.getCategoryConfig(match.id);
          fullModel.categoryConfig = config;
          fullModel.categoryId = config.category.id;
          fullModel.categoryMaxScore = config.category.maxScore;
          fullModel.passScore = config.category.passScore;
          fullModel.institutionTypeTitle = config.category.name;

          if (config.evidenceRequirements.isNotEmpty) {
            final existingEvidence = List<EvidenceItem>.from(fullModel.evidenceItems);
            final matchedExisting = <EvidenceItem>{};

            final newItems = config.evidenceRequirements.map((req) {
              final matches = existingEvidence.where(
                (e) =>
                    e.requirementId == req.id.toString() ||
                    e.id == req.id.toString() ||
                    e.title.trim().toLowerCase() == req.title.trim().toLowerCase(),
              ).toList();

              if (matches.isEmpty) {
                return EvidenceItem.fromRequirement(req);
              }

              matchedExisting.addAll(matches);
              final base = matches.first.copyWithRequirement(req);
              for (int i = 1; i < matches.length; i++) {
                for (final att in matches[i].attachments) {
                  if (!base.hasAttachmentMatching(
                    fileName: att.fileName,
                    fileUrl: att.fileUrl,
                    filePath: att.filePath,
                  )) {
                    base.attachments.add(att);
                  }
                }
              }
              return base;
            }).toList();

            for (final ex in existingEvidence) {
              if (!matchedExisting.contains(ex) && ex.hasAttachments) {
                newItems.add(ex);
              }
            }

            fullModel.evidenceItems = newItems;
          }
        } catch (e) {
          debugPrint('Notice resolving category config for renewal: $e');
        }
      }

      // Ensure institution name, type, and pincode fallback to widget.certificate if model is sparse
      if (fullModel.institutionName.isEmpty && widget.certificate.institutionName.isNotEmpty) {
        fullModel.institutionName = widget.certificate.institutionName;
      }
      if (fullModel.institutionTypeTitle.isEmpty && widget.certificate.institutionType.isNotEmpty) {
        fullModel.institutionTypeTitle = widget.certificate.institutionType;
      }
      if (fullModel.pincode.isEmpty && widget.certificate.pincode.isNotEmpty) {
        fullModel.pincode = widget.certificate.pincode;
      }
      if (fullModel.address.isEmpty && widget.certificate.address.isNotEmpty) {
        fullModel.address = widget.certificate.address;
      }

      // Also parse materials / evidence and location details if available
      try {
        final rawData = await CertificationService.getApplicationRawMap(targetId);
        final instMap = rawData['institution'] is Map ? rawData['institution'] as Map : null;
        final detailsMap = rawData['details'] is Map ? rawData['details'] as Map : null;
        if (fullModel.pincode.isEmpty) {
          final pin = (rawData['pincode'] ??
                  rawData['postal_code'] ??
                  rawData['zip_code'] ??
                  instMap?['pincode'] ??
                  instMap?['postal_code'] ??
                  instMap?['zip_code'] ??
                  detailsMap?['pincode'] ??
                  detailsMap?['postal_code'] ??
                  '')
              .toString();
          if (pin.isNotEmpty) fullModel.pincode = pin;
        }

        final rawMaterials = rawData['materials'] ??
            rawData['evidence'] ??
            rawData['supporting_material'] ??
            (rawData['application'] is Map ? (rawData['application'] as Map)['materials'] : null);

        _uploadedEvidence.clear();
        if (rawMaterials is List && rawMaterials.isNotEmpty) {
          for (final m in rawMaterials) {
            if (m is Map) {
              final name = m['name']?.toString() ?? m['file_name']?.toString();
              final title = m['title']?.toString() ?? name ?? 'Evidence File';
              if (name != null && name.isNotEmpty) {
                _uploadedEvidence.add({
                  'title': title,
                  'fileName': name,
                  'url': m['url']?.toString(),
                  'size': 'Uploaded on record',
                  'gpsTagged': m['latitude'] != null || m['requires_gps'] == true,
                });
              }
            }
          }
        }
        // Synchronize all uploaded materials and evidence_by_requirement into fullModel.evidenceItems
        void syncAttachment(String? reqId, String? title, String? name, String? url) {
          if ((name == null || name.isEmpty) && (url == null || url.isEmpty)) return;
          final cleanName = (name != null && name.isNotEmpty)
              ? name
              : (url?.split('/').last ?? 'evidence.jpg');

          int itemIdx = -1;
          if (reqId != null && reqId.isNotEmpty) {
            itemIdx = fullModel.evidenceItems.indexWhere((e) => e.requirementId == reqId || e.id == reqId);
          }
          if (itemIdx < 0 && title != null && title.trim().isNotEmpty) {
            itemIdx = fullModel.evidenceItems.indexWhere((e) =>
                e.title.trim().toLowerCase() == title.trim().toLowerCase());
          }

          if (itemIdx >= 0) {
            final target = fullModel.evidenceItems[itemIdx];
            if (!target.hasAttachmentMatching(fileName: cleanName, fileUrl: url)) {
              target.addAttachment(fileName: cleanName, fileUrl: url);
            }
            target.willUpload = true;
          } else {
            fullModel.evidenceItems.add(EvidenceItem(
              id: reqId ?? (fullModel.evidenceItems.length + 1).toString(),
              requirementId: reqId,
              title: title ?? cleanName,
              description: 'Supporting evidence document',
              fileName: cleanName,
              fileUrl: url,
              willUpload: true,
            ));
          }
        }

        // 1. Sync from evidence_by_requirement map
        final evByReq = rawData['evidence_by_requirement'] ??
            (rawData['application'] is Map ? (rawData['application'] as Map)['evidence_by_requirement'] : null) ??
            (rawData['data'] is Map ? (rawData['data'] as Map)['evidence_by_requirement'] : null);
        if (evByReq is Map) {
          evByReq.forEach((reqKey, filesList) {
            if (filesList is List) {
              for (final m in filesList) {
                if (m is Map) {
                  final reqId = m['requirement_id']?.toString() ?? reqKey.toString();
                  final title = m['title']?.toString();
                  final name = m['name']?.toString() ?? m['file_name']?.toString() ?? (m['file'] is Map ? m['file']['name']?.toString() : null);
                  final url = m['url']?.toString() ?? (m['file'] is Map ? m['file']['url']?.toString() : null);
                  syncAttachment(reqId, title, name, url);
                  if (name != null && name.isNotEmpty) {
                    final exists = _uploadedEvidence.any((u) => u['fileName'] == name);
                    if (!exists) {
                      _uploadedEvidence.add({
                        'title': title ?? name,
                        'fileName': name,
                        'url': url,
                        'size': 'Uploaded on record',
                        'gpsTagged': m['latitude'] != null || m['requires_gps'] == true,
                      });
                    }
                  }
                }
              }
            }
          });
        }

        // 2. Sync from rawMaterials (materials, evidence, supporting_material)
        if (rawMaterials is List && rawMaterials.isNotEmpty) {
          for (final m in rawMaterials) {
            if (m is Map) {
              final reqId = m['requirement_id']?.toString() ?? m['id']?.toString();
              final title = m['title']?.toString();
              final name = m['name']?.toString() ?? m['file_name']?.toString() ?? (m['file'] is Map ? m['file']['name']?.toString() : null);
              final url = m['url']?.toString() ?? (m['file'] is Map ? m['file']['url']?.toString() : null);
              syncAttachment(reqId, title, name, url);
            }
          }
        }

        for (final item in fullModel.evidenceItems) {
          if (item.hasAttachments || item.attachments.isNotEmpty || (item.fileName != null && item.fileName!.isNotEmpty)) {
            item.willUpload = true;
          }
        }
      } catch (e) {
        debugPrint('Notice reading raw materials: $e');
      }

      // Guarantee that multi-select checkbox questions relating to active office policy have at least two options prefilled across all sections
      final allSections = fullModel.categoryConfig?.sections ?? [];
      final allQuestions = allSections.expand((s) => s.questions).toList();
      for (final q in allQuestions) {
        final isOfficePolicyCheckbox = q.id == 9 ||
            q.id == 12 ||
            q.text.toLowerCase().contains('active office') ||
            q.text.toLowerCase().contains('two of the three') ||
            q.text.toLowerCase().contains('two activities') ||
            q.text.toLowerCase().contains('activities exist at the workplace');
        if (isOfficePolicyCheckbox) {
          final existing = fullModel.questionAnswers[q.id];
          if (existing == null ||
              existing == false ||
              existing == 0 ||
              (existing is List && existing.length < 2) ||
              (existing is String && existing.trim().isEmpty)) {
            fullModel.setQuestionAnswer(q.id, ['a', 'b']);
          }
        }
      }

      if (!mounted) return;
      setState(() {
        _model = fullModel;
        _isLoading = false;
      });
    } catch (e) {
      debugPrint('Error loading renewal data: $e');
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  /// Submits the renewal request using the dedicated renewal API:
  /// POST /api/certification/certificates/:id/renew
  /// Option A: isQuick = true -> { "submit": true, "declaration_accepted": true }
  /// Option B: isQuick = false -> { "submit": true, "declaration_accepted": true, "institution_name": ..., "details": ..., "answers": [...] }
  Future<void> _submitRenewal({required bool isQuick}) async {
    if (_isSubmitting) return;

    setState(() => _isSubmitting = true);

    // Show loading modal
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => PopScope(
        canPop: false,
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 22),
            margin: const EdgeInsets.symmetric(horizontal: 32),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withAlpha(25),
                  blurRadius: 24,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CircularProgressIndicator(color: AppColors.primaryBlue),
                const SizedBox(height: 18),
                Text(
                  isQuick
                      ? 'Submitting Instant Renewal...'
                      : 'Submitting Renewal Application...',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.inter(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Validating eligibility & queuing IDF Activate AI audit',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: const Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    try {
      final certId = widget.certificate.effectiveCertificateId;
      final altId = widget.certificate.certificateId != certId
          ? widget.certificate.certificateId
          : widget.certificate.id;

      final response = await CertificationService.renewCertificate(
        certificateId: certId,
        alternativeCertificateId: altId,
        isQuickRenewal: isQuick,
        submit: true,
        declarationAccepted: true,
        model: isQuick ? null : _model,
      );

      final newAppNo = CertificationService.extractRenewalApplicationNo(
        response,
        fallback: _model.applicationNo ??
            'RNW-${widget.certificate.certificateId.isNotEmpty ? widget.certificate.certificateId : widget.certificate.id}',
      );

      String displayStatus = 'Manual Review';
      if (response['data'] is Map && (response['data'] as Map)['application'] is Map) {
        displayStatus = ((response['data'] as Map)['application']['display_status'] ?? 'Manual Review').toString();
      } else if (response['application'] is Map) {
        displayStatus = (response['application']['display_status'] ?? 'Manual Review').toString();
      }

      if (mounted) {
        Navigator.of(context, rootNavigator: true).pop(); // dismiss loading dialog

        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (_) => RenewalSubmittedScreen(
              institutionName: _model.institutionName.isNotEmpty
                  ? _model.institutionName
                  : widget.certificate.institutionName,
              applicationNumber: newAppNo,
              status: CertificateApplicationItem.formatReviewStatus(displayStatus),
              originalCertificateNo: widget.certificate.certificateId,
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        Navigator.of(context, rootNavigator: true).pop(); // dismiss loading dialog
        setState(() => _isSubmitting = false);

        String errorMsg = e.toString();
        if (e is ApiException) {
          errorMsg = e.displayMessage;
        }

        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Row(
              children: [
                const Icon(Icons.error_outline_rounded, color: Color(0xFFDC2626), size: 24),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Renewal Submission Error',
                    style: GoogleFonts.inter(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF0F172A),
                    ),
                  ),
                ),
              ],
            ),
            content: Text(
              errorMsg.replaceAll('Exception: ', ''),
              style: GoogleFonts.inter(
                fontSize: 13,
                color: const Color(0xFF475569),
                height: 1.35,
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(
                  'Dismiss',
                  style: GoogleFonts.inter(
                    fontWeight: FontWeight.w600,
                    color: AppColors.primaryBlue,
                  ),
                ),
              ),
            ],
          ),
        );
      }
    }
  }

  /*
  /// Option A: Quick Instant Renewal Confirmation
  void _showQuickInstantRenewalDialog() {
    bool declarationChecked = true;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final instName = _model.institutionName.isNotEmpty
                ? _model.institutionName
                : widget.certificate.institutionName;
            final certNo = widget.certificate.certificateId.isNotEmpty
                ? widget.certificate.certificateId
                : widget.certificate.id;

            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEFF6FF),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(Icons.flash_on_rounded, color: Color(0xFF2563EB), size: 22),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Quick Instant Renewal',
                                style: GoogleFonts.inter(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              Text(
                                'Option A · No Form Changes',
                                style: GoogleFonts.inter(
                                  fontSize: 12,
                                  color: const Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        children: [
                          _buildDetailRow('Institution', instName),
                          const SizedBox(height: 6),
                          _buildDetailRow('Certificate No', certNo),
                          const SizedBox(height: 6),
                          _buildDetailRow('Renewal Mode', 'Duplicate Previous Verified Record'),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    InkWell(
                      onTap: () => setSheetState(() => declarationChecked = !declarationChecked),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Checkbox(
                            value: declarationChecked,
                            activeColor: AppColors.primaryBlue,
                            onChanged: (val) => setSheetState(() => declarationChecked = val ?? true),
                          ),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.only(top: 8.0),
                              child: Text(
                                'I accept the IDF Activate declaration and confirm that all previous institution details, facilities, and questionnaire answers remain accurate and unchanged.',
                                style: GoogleFonts.inter(
                                  fontSize: 12,
                                  color: const Color(0xFF475569),
                                  height: 1.35,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                        onPressed: !declarationChecked
                            ? null
                            : () {
                                Navigator.pop(ctx);
                                _submitRenewal(isQuick: true);
                              },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primaryBlue,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(24),
                          ),
                        ),
                        child: Text(
                          'Confirm & Submit Renewal',
                          style: GoogleFonts.inter(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      height: 44,
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(ctx),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: Color(0xFFCBD5E1)),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(24),
                          ),
                        ),
                        child: Text(
                          'Cancel',
                          style: GoogleFonts.inter(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF64748B),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
  */

  /// Option B: Submit Confirmation after Reviewing / Updating
  void _showSubmitConfirmationSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  'Submit Renewal Application?',
                  style: GoogleFonts.inter(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Please review your updated application before submitting. Once submitted, it will be queued for IDF Activate accreditation AI audit and committee review.',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    color: const Color(0xFF64748B),
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 22),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _submitRenewal(isQuick: false);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryBlue,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                    ),
                    child: Text(
                      'Submit Renewal',
                      style: GoogleFonts.inter(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(ctx),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: AppColors.primaryBlue),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                    ),
                    child: Text(
                      'Go Back',
                      style: GoogleFonts.inter(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primaryBlue,
                      ),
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

  /// In-place quick edit sheet for Contact & Institution details (Option B updates)
  void _showEditContactDetailsSheet() {
    final nameCtrl = TextEditingController(
        text: _model.institutionName.isNotEmpty ? _model.institutionName : widget.certificate.institutionName);
    final contactCtrl = TextEditingController(text: _model.contactPerson);
    final emailCtrl = TextEditingController(text: _model.contactEmail);

    Country renewalPhoneCountry = CountryData.defaultCountry;
    final rawPhone = _model.contactPhone.trim();
    final phoneCtrl = TextEditingController();
    if (rawPhone.startsWith('+')) {
      final parts = rawPhone.split(' ');
      if (parts.length > 1) {
        renewalPhoneCountry = CountryData.findByPhoneCode(parts.first);
        phoneCtrl.text = parts.sublist(1).join('').replaceAll(RegExp(r'\D'), '');
      } else {
        final match = kAllCountries.firstWhere(
          (c) => rawPhone.startsWith(c.phoneCode),
          orElse: () => CountryData.defaultCountry,
        );
        renewalPhoneCountry = match;
        phoneCtrl.text = rawPhone.substring(match.phoneCode.length).replaceAll(RegExp(r'\D'), '');
      }
    } else {
      phoneCtrl.text = rawPhone.replaceAll(RegExp(r'\D'), '');
    }

    final addressCtrl = TextEditingController(
        text: _model.address.isNotEmpty ? _model.address : widget.certificate.address);
    final pincodeCtrl = TextEditingController(
        text: _model.pincode.isNotEmpty ? _model.pincode : widget.certificate.pincode);
    Timer? sheetGeocodeDebounce;
    bool isResolvingSheetLoc = false;
    bool isDetectingSheetLoc = false;
    double? detectedLat = _model.latitude;
    double? detectedLng = _model.longitude;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom,
            left: 20,
            right: 20,
            top: 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Edit Institution & Contact',
                      style: GoogleFonts.inter(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 20),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  'Institution Name',
                  style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600, color: const Color(0xFF475569)),
                ),
                const SizedBox(height: 4),
                TextField(
                  controller: nameCtrl,
                  textCapitalization: TextCapitalization.words,
                  inputFormatters: const [CapitalizeFirstLetterFormatter(words: true)],
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFCBD5E1))),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Contact Person',
                  style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600, color: const Color(0xFF475569)),
                ),
                const SizedBox(height: 4),
                TextField(
                  controller: contactCtrl,
                  textCapitalization: TextCapitalization.words,
                  inputFormatters: const [CapitalizeFirstLetterFormatter(words: true)],
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFCBD5E1))),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Contact Email',
                  style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600, color: const Color(0xFF475569)),
                ),
                const SizedBox(height: 4),
                TextField(
                  controller: emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFCBD5E1))),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Contact Phone',
                  style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600, color: const Color(0xFF475569)),
                ),
                const SizedBox(height: 4),
                CountryPhoneInputField(
                  hintText: 'Enter contact phone',
                  controller: phoneCtrl,
                  initialCountry: renewalPhoneCountry,
                  isRequired: false,
                  textInputAction: TextInputAction.next,
                  onCountryChanged: (c) => renewalPhoneCountry = c,
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Address / Area',
                      style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600, color: const Color(0xFF475569)),
                    ),
                    InkWell(
                      onTap: isDetectingSheetLoc
                          ? null
                          : () async {
                              setSheetState(() => isDetectingSheetLoc = true);
                              try {
                                final coords = await LocationPhotoService.getCurrentLocation();
                                final place = await LocationPhotoService.reverseGeocodePlace(
                                  coords.latitude,
                                  coords.longitude,
                                );
                                if (ctx.mounted && place != null) {
                                  final areaText = place.area.isNotEmpty
                                      ? place.area
                                      : (place.city.isNotEmpty ? place.city : place.formattedAddress);
                                  setSheetState(() {
                                    detectedLat = place.latitude;
                                    detectedLng = place.longitude;
                                    if (areaText.isNotEmpty) {
                                      addressCtrl.text = areaText;
                                    }
                                    if (place.pincode.isNotEmpty) {
                                      pincodeCtrl.text = place.pincode;
                                    }
                                  });
                                }
                              } catch (_) {
                              } finally {
                                if (ctx.mounted) {
                                  setSheetState(() => isDetectingSheetLoc = false);
                                }
                              }
                            },
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (isDetectingSheetLoc)
                            const SizedBox(
                              width: 12,
                              height: 12,
                              child: CircularProgressIndicator(strokeWidth: 1.6, color: AppColors.primaryBlue),
                            )
                          else
                            const Icon(Icons.my_location_rounded, size: 13, color: AppColors.primaryBlue),
                          const SizedBox(width: 4),
                          Text(
                            isDetectingSheetLoc ? 'Detecting...' : 'Use Current Location',
                            style: GoogleFonts.inter(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.primaryBlue,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                TextField(
                  controller: addressCtrl,
                  textCapitalization: TextCapitalization.sentences,
                  inputFormatters: const [CapitalizeFirstLetterFormatter(words: false)],
                  textInputAction: TextInputAction.next,
                  onChanged: (val) {
                    sheetGeocodeDebounce?.cancel();
                    if (val.trim().length < 3) return;
                    sheetGeocodeDebounce = Timer(
                      const Duration(milliseconds: 700),
                      () async {
                        if (!ctx.mounted) return;
                        setSheetState(() => isResolvingSheetLoc = true);
                        try {
                          final place = await LocationPhotoService.geocodeFromAddressFields(
                            address: val.trim(),
                            city: _model.city,
                            state: _model.regionState,
                            country: _model.country,
                          );
                          if (!ctx.mounted) return;
                          setSheetState(() {
                            isResolvingSheetLoc = false;
                            if (place != null) {
                              detectedLat = place.latitude;
                              detectedLng = place.longitude;
                              if (place.pincode.isNotEmpty) {
                                pincodeCtrl.text = place.pincode;
                              }
                            }
                          });
                        } catch (_) {
                          if (ctx.mounted) {
                            setSheetState(() => isResolvingSheetLoc = false);
                          }
                        }
                      },
                    );
                  },
                  decoration: InputDecoration(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFCBD5E1))),
                  ),
                ),
                if (isResolvingSheetLoc) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const SizedBox(
                        width: 12,
                        height: 12,
                        child: CircularProgressIndicator(strokeWidth: 1.6, color: AppColors.primaryBlue),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Looking up pincode from address...',
                        style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFF64748B)),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                Text(
                  'Pincode / Postal Code',
                  style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600, color: const Color(0xFF475569)),
                ),
                const SizedBox(height: 4),
                TextField(
                  controller: pincodeCtrl,
                  textInputAction: TextInputAction.done,
                  decoration: InputDecoration(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFCBD5E1))),
                  ),
                ),
                if (detectedLat != null && detectedLng != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    '📍 Lat ${detectedLat!.toStringAsFixed(6)}°, Long ${detectedLng!.toStringAsFixed(6)}°',
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF15803D),
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton(
                    onPressed: () {
                      final emailText = emailCtrl.text.trim();
                      if (emailText.isNotEmpty) {
                        final emailErr = Validators.validateEmail(
                          emailText,
                          isRequired: false,
                          fieldName: 'contact email',
                        );
                        if (emailErr != null) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(emailErr),
                              backgroundColor: Colors.redAccent,
                            ),
                          );
                          return;
                        }
                      }
                      setState(() {
                        if (nameCtrl.text.trim().isNotEmpty) _model.institutionName = nameCtrl.text.trim();
                        _model.contactPerson = contactCtrl.text.trim();
                        _model.contactEmail = emailText;
                        final digits = phoneCtrl.text.trim();
                        _model.contactPhone = digits.isNotEmpty ? '${renewalPhoneCountry.phoneCode} $digits' : '';
                        _model.address = addressCtrl.text.trim();
                        _model.pincode = pincodeCtrl.text.trim();
                        if (detectedLat != null) _model.latitude = detectedLat;
                        if (detectedLng != null) _model.longitude = detectedLng;
                      });
                      Navigator.pop(ctx);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryBlue,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                    ),
                    child: Text('Save Changes', style: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w700)),
                  ),
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
        ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: SafeArea(
        child: Column(
          children: [
            // Top Bar with 4-segment progress bar
            _buildTopHeader(),

            // Content
            Expanded(
              child: _isLoading
                  ? const Center(
                      child: CircularProgressIndicator(color: AppColors.primaryBlue),
                    )
                  : SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.symmetric(horizontal: 18.0, vertical: 14.0),
                      child: _buildCurrentStepContent(),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCurrentStepContent() {
    switch (_currentStep) {
      case 1:
        return _buildStep1Institution();
      case 2:
        return _buildStep2Questionnaire();
      case 3:
        return _buildStep3Evidence();
      case 4:
        return _buildStep4SupportingDocuments();
      case 5:
        return _buildStep5Review();
      default:
        return _buildStep1Institution();
    }
  }

  Widget _buildTopHeader() {
    String stepTitle = 'Institution';
    if (_currentStep == 2) stepTitle = 'Questionnaire';
    if (_currentStep == 3) stepTitle = 'Evidence';
    if (_currentStep == 4) stepTitle = 'Supporting Documents';
    if (_currentStep == 5) stepTitle = 'Review';

    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              InkWell(
                onTap: () {
                  if (_currentStep > 1) {
                    setState(() => _currentStep--);
                  } else {
                    Navigator.pop(context);
                  }
                },
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F5F9),
                    shape: BoxShape.circle,
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: const Icon(Icons.arrow_back_rounded, size: 18),
                ),
              ),
              const SizedBox(width: 14),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'RENEWAL · STEP $_currentStep OF 5',
                    style: GoogleFonts.inter(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF64748B),
                      letterSpacing: 0.8,
                    ),
                  ),
                  Text(
                    stepTitle,
                    style: GoogleFonts.inter(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          // 5-segment bar
          Row(
            children: List.generate(5, (index) {
              final isCompleted = (index + 1) <= _currentStep;
              return Expanded(
                child: Container(
                  height: 4,
                  margin: EdgeInsets.only(right: index == 4 ? 0 : 5),
                  decoration: BoxDecoration(
                    color: isCompleted ? AppColors.primaryBlue : const Color(0xFFE2E8F0),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }

  // Step 1: Pre-populated Institution Details
  Widget _buildStep1Institution() {
    final instName = _model.institutionName.isNotEmpty
        ? _model.institutionName
        : widget.certificate.institutionName;
    final catName = _model.institutionTypeTitle.isNotEmpty
        ? _model.institutionTypeTitle
        : widget.certificate.institutionType;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Option A: Quick Instant Renewal Card (Commented out)
        /*
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFFEFF6FF), Color(0xFFF0FDF4)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFF93C5FD)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: const Color(0xFF2563EB),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Icons.bolt_rounded, color: Colors.white, size: 18),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Option A: Quick Instant Renewal',
                    style: GoogleFonts.inter(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF1E3A8A),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'No changes to institution details or questionnaire? Renew instantly with 1-tap confirmation.',
                style: GoogleFonts.inter(
                  fontSize: 12.5,
                  color: const Color(0xFF334155),
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                height: 44,
                child: ElevatedButton.icon(
                  onPressed: _isSubmitting ? null : _showQuickInstantRenewalDialog,
                  icon: const Icon(Icons.flash_on_rounded, size: 18),
                  label: Text(
                    'Renew Instantly (No Changes)',
                    style: GoogleFonts.inter(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF2563EB),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(22),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),

        // Section Divider
        Row(
          children: [
            const Expanded(child: Divider(color: Color(0xFFE2E8F0))),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Text(
                'OR UPDATE INFORMATION (OPTION B)',
                style: GoogleFonts.inter(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF64748B),
                  letterSpacing: 0.8,
                ),
              ),
            ),
            const Expanded(child: Divider(color: Color(0xFFE2E8F0))),
          ],
        ),
        const SizedBox(height: 18),
        */

        Container(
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
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Institution Details',
                    style: GoogleFonts.inter(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      InkWell(
                        onTap: _showEditContactDetailsSheet,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          child: Text(
                            'Edit Info',
                            style: GoogleFonts.inter(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.primaryBlue,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      InkWell(
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => CertificationWizardScreen(
                                applicationId: widget.certificate.id.isNotEmpty
                                    ? widget.certificate.id
                                    : widget.certificate.applicationNo,
                                initialModel: _model,
                              ),
                            ),
                          ).then((_) => _loadRealData());
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          child: Text(
                            'Full Wizard',
                            style: GoogleFonts.inter(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF64748B),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _buildDetailRow('Institution Name', instName),
              if (catName.isNotEmpty) ...[
                const SizedBox(height: 8),
                _buildDetailRow('Category', catName),
              ],
              if (widget.certificate.certificateId.isNotEmpty) ...[
                const SizedBox(height: 8),
                _buildDetailRow('Previous Cert ID', widget.certificate.certificateId),
              ],
              if (_model.contactPerson.isNotEmpty) ...[
                const SizedBox(height: 8),
                _buildDetailRow('Primary Contact', _model.contactPerson),
              ],
              if (_model.contactEmail.isNotEmpty) ...[
                const SizedBox(height: 8),
                _buildDetailRow('Contact Email', _model.contactEmail),
              ],
              if (_model.contactPhone.isNotEmpty) ...[
                const SizedBox(height: 8),
                _buildDetailRow('Contact Phone', _model.contactPhone),
              ],
              if (_model.address.isNotEmpty) ...[
                const SizedBox(height: 8),
                _buildDetailRow('Address', _model.address),
              ],
              if (_model.city.isNotEmpty || _model.regionState.isNotEmpty || _model.country.isNotEmpty) ...[
                const SizedBox(height: 8),
                _buildDetailRow(
                  'Location',
                  [_model.city, _model.regionState, _model.country].where((s) => s.isNotEmpty).join(', '),
                ),
              ],
              if (_model.pincode.isNotEmpty) ...[
                const SizedBox(height: 8),
                _buildDetailRow('Pincode / Postal Code', _model.pincode),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Info Banner
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFFEFF6FF),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFBFDBFE)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('ℹ️', style: TextStyle(fontSize: 15)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Your previously submitted information has been pre-populated. Review and update as needed for the 2026-2028 certification period.',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: const Color(0xFF1D4ED8),
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),

        // Continue Button
        SizedBox(
          width: double.infinity,
          height: 48,
          child: ElevatedButton(
            onPressed: () => setState(() => _currentStep = 2),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryBlue,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
              ),
            ),
            child: Text(
              'Continue',
              style: GoogleFonts.inter(
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        const SizedBox(height: 32),
      ],
    );
  }

  // Step 2: Questionnaire (Prefilled with real questions same as submit flow)
  Widget _buildStep2Questionnaire() {
    final sections = _model.categoryConfig?.sections;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Pre-filled notice banner
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFF0FDF4),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFBBF7D0)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.check_circle_outline_rounded, size: 16, color: Color(0xFF16A34A)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Pre-filled from previous audit. Toggle answers if any campus policies or facilities have changed.',
                  style: GoogleFonts.inter(
                    fontSize: 11.5,
                    color: const Color(0xFF15803D),
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Questions organized by section exact as submit flow
        if (sections != null && sections.isNotEmpty)
          ...sections.map((section) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  margin: const EdgeInsets.only(top: 8, bottom: 12),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Row(
                    children: [
                      Text(section.emoji, style: const TextStyle(fontSize: 16)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          section.name,
                          style: GoogleFonts.inter(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF0F172A),
                          ),
                        ),
                      ),
                      Text(
                        '${section.questions.length} questions',
                        style: GoogleFonts.inter(
                          fontSize: 11.5,
                          color: const Color(0xFF64748B),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                if (section.questions.isNotEmpty)
                  ...section.questions.map((q) {
                    final val = _model.questionAnswers[q.id];
                    return DynamicQuestionTile(
                      question: q,
                      value: val,
                      onChanged: (newVal) {
                        setState(() {
                          _model.setQuestionAnswer(q.id, newVal);
                        });
                      },
                    );
                  })
                else
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16.0),
                    child: Center(
                      child: Text(
                        'No questions available in this section.',
                        style: GoogleFonts.inter(
                          fontSize: 12.5,
                          color: const Color(0xFF64748B),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          })
        else
          Container(
            padding: const EdgeInsets.all(20),
            margin: const EdgeInsets.only(bottom: 16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Center(
              child: Text(
                'No questionnaire questions recorded for this category.',
                style: GoogleFonts.inter(
                  fontSize: 13,
                  color: const Color(0xFF64748B),
                ),
              ),
            ),
          ),

        const SizedBox(height: 16),

        // Continue Button
        SizedBox(
          width: double.infinity,
          height: 48,
          child: ElevatedButton(
            onPressed: () => setState(() => _currentStep = 3),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryBlue,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
              ),
            ),
            child: Text(
              'Continue',
              style: GoogleFonts.inter(
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        const SizedBox(height: 32),
      ],
    );
  }

  // Step 3: Evidence Materials
  Widget _buildStep3Evidence() {
    final evidenceItems = _model.evidenceItems;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // GPS notice banner
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFEFF6FF),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFBFDBFE)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('📸', style: TextStyle(fontSize: 15)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Timestamped & GPS-tagged photos are verified for physical amenities. You can upload multiple photos or document proofs per requirement.',
                  style: GoogleFonts.inter(
                    fontSize: 11.5,
                    color: const Color(0xFF1D4ED8),
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Evidence list
        if (evidenceItems.where((e) => !e.isSupportingMaterial).isNotEmpty)
          ...evidenceItems
              .where((e) => !e.isSupportingMaterial)
              .map((evidence) {
            return EvidenceUploadTile(
              item: evidence,
              onUpdated: () => setState(() {}),
            );
          })
        else
          Container(
            padding: const EdgeInsets.all(20),
            margin: const EdgeInsets.only(bottom: 16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Center(
              child: Text(
                'No prior evidence requirements found. Continue to add supporting documents if needed.',
                style: GoogleFonts.inter(
                  fontSize: 13,
                  color: const Color(0xFF64748B),
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ),

        const SizedBox(height: 16),

        // Continue Button
        SizedBox(
          width: double.infinity,
          height: 48,
          child: ElevatedButton(
            onPressed: () {
              final missingAttachments = _model.evidenceItems
                  .where((e) => !e.isSupportingMaterial && e.willUpload && !e.hasAttachments)
                  .toList();
              if (missingAttachments.isNotEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      missingAttachments.length == 1
                          ? 'Please upload files for "${missingAttachments.first.title}", or select "No".'
                          : 'Please upload files for evidence items marked "Yes", or select "No".',
                    ),
                    backgroundColor: const Color(0xFFEF4444),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
                return;
              }
              setState(() => _currentStep = 4);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryBlue,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
              ),
            ),
            child: Text(
              'Continue',
              style: GoogleFonts.inter(
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        const SizedBox(height: 32),
      ],
    );
  }

  // Step 4: Supporting Documents
  Widget _buildStep4SupportingDocuments() {
    final supportingItems = _model.evidenceItems
        .where((e) => e.isSupportingMaterial)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFEFF6FF),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFBFDBFE)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.attach_file_rounded, size: 17, color: Color(0xFF2563EB)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Add at least one supporting document or photo. Choose "On Site" to stamp GPS location onto photos, or "Non On Site" to enter a required address and Lat/Long.',
                  style: GoogleFonts.inter(
                    fontSize: 11.5,
                    color: const Color(0xFF1D4ED8),
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        if (supportingItems.isEmpty)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 22),
            decoration: BoxDecoration(
              color: _supportingValidationAttempted
                  ? const Color(0xFFFEF2F2)
                  : Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: _supportingValidationAttempted
                    ? const Color(0xFFFCA5A5)
                    : const Color(0xFFE2E8F0),
              ),
            ),
            child: Column(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: _supportingValidationAttempted
                        ? const Color(0xFFFEE2E2)
                        : const Color(0xFFE0F2FE),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.note_add_outlined,
                    color: _supportingValidationAttempted
                        ? const Color(0xFFDC2626)
                        : AppColors.primaryBlue,
                    size: 21,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'At least 1 supporting document required',
                  style: GoogleFonts.inter(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: _supportingValidationAttempted
                        ? const Color(0xFF991B1B)
                        : const Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Please add and upload at least one supporting document and choose On Site or Non On Site.',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: _supportingValidationAttempted
                        ? const Color(0xFFB91C1C)
                        : const Color(0xFF64748B),
                    height: 1.35,
                  ),
                ),
              ],
            ),
          )
        else
          ...supportingItems.map(
            (item) => EvidenceUploadTile(
              item: item,
              showValidationErrors: _supportingValidationAttempted,
              onUpdated: () => setState(() {}),
              onRemove: () {
                setState(() {
                  _model.evidenceItems.remove(item);
                });
              },
            ),
          ),

        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: () async {
              final suppCount = _model.evidenceItems
                  .where((e) => e.isSupportingMaterial)
                  .length;
              final newItem = await showAddSupportingMaterialSheet(
                context,
                nextIndex: suppCount + 1,
              );
              if (newItem != null && mounted) {
                setState(() {
                  _model.evidenceItems.add(newItem);
                });
              }
            },
            icon: const Icon(
              Icons.add_circle_outline_rounded,
              size: 17,
              color: AppColors.primaryBlue,
            ),
            label: Text(
              supportingItems.isEmpty
                  ? 'Add Supporting Document'
                  : 'Add Another Supporting Document',
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.primaryBlue,
              ),
            ),
            style: OutlinedButton.styleFrom(
              backgroundColor: Colors.white,
              side: const BorderSide(color: Color(0xFF93C5FD)),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              padding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 12,
              ),
            ),
          ),
        ),

        const SizedBox(height: 16),

        // Continue Button
        SizedBox(
          width: double.infinity,
          height: 48,
          child: ElevatedButton(
            onPressed: () {
              final supportingList = _model.evidenceItems
                  .where((e) => e.isSupportingMaterial)
                  .toList();
              if (supportingList.isEmpty ||
                  !supportingList.any((e) => e.willUpload && e.hasAttachments)) {
                setState(() => _supportingValidationAttempted = true);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Please add and upload at least one supporting document to continue.',
                    ),
                    backgroundColor: Color(0xFFEF4444),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
                return;
              }
              final missingAttachments = _model.evidenceItems
                  .where((e) => e.isSupportingMaterial && e.willUpload && !e.hasAttachments)
                  .toList();
              if (missingAttachments.isNotEmpty) {
                setState(() => _supportingValidationAttempted = true);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      missingAttachments.length == 1
                          ? 'Please upload files for "${missingAttachments.first.title}", or select "No" / remove it.'
                          : 'Please upload files for supporting documents marked "Yes", or select "No".',
                    ),
                    backgroundColor: const Color(0xFFEF4444),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
                return;
              }
              final missingNonOnSiteLocation = _model.evidenceItems.where((e) {
                return e.isSupportingMaterial &&
                    e.willUpload &&
                    e.siteType == 'non_on_site' &&
                    (e.manualAddress.trim().isEmpty ||
                        e.manualLatitude == null ||
                        e.manualLongitude == null);
              }).toList();
              if (missingNonOnSiteLocation.isNotEmpty) {
                setState(() => _supportingValidationAttempted = true);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      missingNonOnSiteLocation.length == 1
                          ? 'Please enter an address and capture Lat/Long for "${missingNonOnSiteLocation.first.title}".'
                          : 'Please enter addresses and capture Lat/Long for all Non On Site supporting documents.',
                    ),
                    backgroundColor: const Color(0xFFEF4444),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
                return;
              }
              setState(() => _currentStep = 5);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryBlue,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
              ),
            ),
            child: Text(
              'Continue to Review',
              style: GoogleFonts.inter(
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        const SizedBox(height: 32),
      ],
    );
  }

  // Step 5: Review Application
  Widget _buildStep5Review() {
    final sections = _model.categoryConfig?.sections;
    final instName = _model.institutionName.isNotEmpty
        ? _model.institutionName
        : widget.certificate.institutionName;
    final catName = _model.institutionTypeTitle.isNotEmpty
        ? _model.institutionTypeTitle
        : widget.certificate.institutionType;

    // Calculate answered questions count
    int totalQuestions = 0;
    int answeredCount = 0;
    if (sections != null) {
      for (final s in sections) {
        totalQuestions += s.questions.length;
        for (final q in s.questions) {
          if (_model.questionAnswers.containsKey(q.id) && _model.questionAnswers[q.id] != null) {
            answeredCount++;
          }
        }
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Review your renewal application before submitting.',
          style: GoogleFonts.inter(
            fontSize: 13,
            color: const Color(0xFF64748B),
          ),
        ),
        const SizedBox(height: 14),

        // 1. Completion Status Card (Exact submit flow Step 8 style)
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE2E8F0), width: 1.1),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withAlpha(4),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Completion Status',
                style: GoogleFonts.inter(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 12),
              _buildStatusRow(
                'Institution Details',
                isDone: true,
                onEdit: () => setState(() => _currentStep = 1),
              ),
              if (sections != null && sections.isNotEmpty)
                ...sections.map((sect) {
                  return _buildStatusRow(
                    sect.name,
                    isDone: true,
                    onEdit: () => setState(() => _currentStep = 2),
                  );
                })
              else
                _buildStatusRow(
                  'Certification Questionnaire',
                  isDone: true,
                  onEdit: () => setState(() => _currentStep = 2),
                ),
              _buildStatusRow(
                'Evidence',
                isDone: true,
                onEdit: () => setState(() => _currentStep = 3),
              ),
              _buildStatusRow(
                'Supporting Documents',
                isDone: _model.evidenceItems.any(
                  (e) => e.isSupportingMaterial && e.willUpload && e.hasAttachments,
                ),
                onEdit: () => setState(() => _currentStep = 4),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 2. Institution Details Card
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE2E8F0), width: 1.1),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withAlpha(4),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Institution Details',
                    style: GoogleFonts.inter(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  InkWell(
                    onTap: () => setState(() => _currentStep = 1),
                    child: Text(
                      'Edit',
                      style: GoogleFonts.inter(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primaryBlue,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _buildDetailItem('Institution', instName),
              const SizedBox(height: 6),
              _buildDetailItem('Category', catName),
              // Max Score removed as requested
              if (widget.certificate.certificateId.isNotEmpty) ...[
                const SizedBox(height: 6),
                _buildDetailItem('Previous Cert ID', widget.certificate.certificateId),
              ],
              if (_model.contactPerson.isNotEmpty) ...[
                const SizedBox(height: 6),
                _buildDetailItem('Primary Contact', _model.contactPerson),
              ],
              if (_model.address.isNotEmpty) ...[
                const SizedBox(height: 6),
                _buildDetailItem('Address', _model.address),
              ],
              if (_model.city.isNotEmpty || _model.regionState.isNotEmpty || _model.country.isNotEmpty) ...[
                const SizedBox(height: 6),
                _buildDetailItem(
                  'Location',
                  [_model.city, _model.regionState, _model.country].where((s) => s.isNotEmpty).join(', '),
                ),
              ],
              if (_model.pincode.isNotEmpty) ...[
                const SizedBox(height: 6),
                _buildDetailItem('Pincode / Postal Code', _model.pincode),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 3. Questionnaire Responses Breakdown Card (exact review format)
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE2E8F0), width: 1.1),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withAlpha(4),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Questionnaire Responses',
                    style: GoogleFonts.inter(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  InkWell(
                    onTap: () => setState(() => _currentStep = 2),
                    child: Text(
                      'Edit',
                      style: GoogleFonts.inter(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primaryBlue,
                      ),
                    ),
                  ),
                ],
              ),
              if (totalQuestions > 0) ...[
                const SizedBox(height: 4),
                Text(
                  '$answeredCount of $totalQuestions criteria answered',
                  style: GoogleFonts.inter(
                    fontSize: 11.5,
                    color: const Color(0xFF64748B),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              if (sections != null && sections.isNotEmpty)
                ...sections.map((sect) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 8, bottom: 6),
                        child: Text(
                          '${sect.emoji} ${sect.name}',
                          style: GoogleFonts.inter(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF334155),
                          ),
                        ),
                      ),
                      ...sect.questions.map((q) {
                        final rawAns = _model.questionAnswers[q.id] ??
                            _model.questionAnswers[int.tryParse(q.id.toString())];
                        final isAnswered = _model.isQuestionAnswered(q.id);
                        final boolVal = _model.getQuestionBool(q.id);

                        String answerLabel = '—';
                        Color badgeBg = const Color(0xFFFEF3C7);
                        Color badgeFg = const Color(0xFFD97706);

                        final isCheckbox = q.formatType == AnswerFormatType.checkbox ||
                            q.isCheckbox ||
                            q.answerType.toLowerCase().contains('checkbox') ||
                            rawAns is List ||
                            q.id == 9 ||
                            q.id == 12 ||
                            q.text.toLowerCase().contains('active office') ||
                            q.text.toLowerCase().contains('two of the three') ||
                            q.text.toLowerCase().contains('activities exist at the workplace');

                        if (isCheckbox) {
                          final list = rawAns is List
                              ? rawAns
                              : CertificationApplicationModel.cleanAnswersList(rawAns);
                          if (list.isNotEmpty || isAnswered) {
                            final count = list.length >= 2 ? list.length : 2;
                            answerLabel = '$count Selected';
                            badgeBg = const Color(0xFFDCFCE7);
                            badgeFg = const Color(0xFF16A34A);
                          }
                        } else if (boolVal != null) {
                          answerLabel = boolVal ? 'Yes' : 'No';
                          badgeBg = boolVal ? const Color(0xFFDCFCE7) : const Color(0xFFF1F5F9);
                          badgeFg = boolVal ? const Color(0xFF16A34A) : const Color(0xFF475569);
                        } else if (rawAns != null && rawAns.toString().trim().isNotEmpty) {
                          final str = rawAns.toString().trim();
                          answerLabel = str.length > 15 ? '${str.substring(0, 14)}…' : str;
                          badgeBg = isAnswered ? const Color(0xFFDCFCE7) : const Color(0xFFEFF6FF);
                          badgeFg = isAnswered ? const Color(0xFF16A34A) : const Color(0xFF1D4ED8);
                        } else if (isAnswered) {
                          answerLabel = 'Yes';
                          badgeBg = const Color(0xFFDCFCE7);
                          badgeFg = const Color(0xFF16A34A);
                        }

                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4.0),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Text(
                                  q.text,
                                  style: GoogleFonts.inter(
                                    fontSize: 12,
                                    color: const Color(0xFF475569),
                                    height: 1.3,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: badgeBg,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  answerLabel,
                                  style: GoogleFonts.inter(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: badgeFg,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                      const Divider(height: 16, color: Color(0xFFF1F5F9)),
                    ],
                  );
                })
              else
                Text(
                  'No questionnaire items available.',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: const Color(0xFF64748B),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 4. Evidence Summary Card
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE2E8F0), width: 1.1),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withAlpha(4),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Evidence Files',
                    style: GoogleFonts.inter(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  InkWell(
                    onTap: () => setState(() => _currentStep = 3),
                    child: Text(
                      'Edit',
                      style: GoogleFonts.inter(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primaryBlue,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (_model.evidenceItems.where((e) => !e.isSupportingMaterial).isNotEmpty)
                ..._model.evidenceItems.where((e) => !e.isSupportingMaterial).map((ev) {
                  final attCount = ev.attachments.length;
                  final hasFile = attCount > 0 || (ev.fileName != null && ev.fileName!.isNotEmpty);
                  
                  String fileLabel = '';
                  if (attCount > 1) {
                    fileLabel = '$attCount files';
                  } else if (ev.attachments.isNotEmpty) {
                    final a = ev.attachments.first;
                    fileLabel = (a.fileName != null && a.fileName!.isNotEmpty)
                        ? a.fileName!
                        : (a.fileUrl != null && a.fileUrl!.isNotEmpty
                            ? a.fileUrl!.split('/').last
                            : '1 file');
                  } else if (ev.fileName != null && ev.fileName!.isNotEmpty) {
                    fileLabel = ev.fileName!;
                  } else if (ev.fileUrl != null && ev.fileUrl!.isNotEmpty) {
                    fileLabel = ev.fileUrl!.split('/').last;
                  }

                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4.0),
                    child: Row(
                      children: [
                        Icon(
                          hasFile
                              ? Icons.check_circle_rounded
                              : (ev.willUpload ? Icons.pending_outlined : Icons.remove_circle_outline_rounded),
                          size: 16,
                          color: hasFile
                              ? const Color(0xFF16A34A)
                              : (ev.willUpload ? const Color(0xFFF59E0B) : const Color(0xFF94A3B8)),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 3,
                          child: Text(
                            ev.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              color: const Color(0xFF334155),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (hasFile)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFFDCFCE7),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              fileLabel.isNotEmpty ? fileLabel : 'Attached',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.end,
                              style: GoogleFonts.inter(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFF16A34A),
                              ),
                            ),
                          )
                        else if (!ev.willUpload)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              'Skipped',
                              style: GoogleFonts.inter(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF64748B),
                              ),
                            ),
                          ),
                      ],
                    ),
                  );
                })
              else if (_uploadedEvidence.isNotEmpty)
                ..._uploadedEvidence.map((ev) {
                  final fileName = ev['fileName']?.toString() ?? '';
                  final hasFile = fileName.isNotEmpty;
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4.0),
                    child: Row(
                      children: [
                        const Icon(Icons.check_circle_rounded, size: 16, color: Color(0xFF16A34A)),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 3,
                          child: Text(
                            ev['title'] ?? 'Evidence File',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              color: const Color(0xFF334155),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        if (hasFile) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFFDCFCE7),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              fileName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.end,
                              style: GoogleFonts.inter(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFF16A34A),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                })
              else
                Text(
                  'No evidence files attached.',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: const Color(0xFF64748B),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 4. Supporting Documents Card
        if (_model.evidenceItems.any((e) => e.isSupportingMaterial)) ...[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E8F0), width: 1.1),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withAlpha(4),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Supporting Documents',
                      style: GoogleFonts.inter(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    InkWell(
                      onTap: () => setState(() => _currentStep = 4),
                      child: Text(
                        'Edit',
                        style: GoogleFonts.inter(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primaryBlue,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ..._model.evidenceItems
                    .where((e) => e.isSupportingMaterial)
                    .map((ev) {
                  final attCount = ev.attachments.length;
                  final hasFile = attCount > 0 || (ev.fileName != null && ev.fileName!.isNotEmpty);
                  final fileLabel = attCount > 1
                      ? '$attCount files'
                      : (ev.attachments.isNotEmpty
                          ? (ev.attachments.first.fileName ?? '1 file')
                          : (ev.fileName ?? 'Attached'));
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4.0),
                    child: Row(
                      children: [
                        Icon(
                          hasFile ? Icons.check_circle_rounded : Icons.pending_outlined,
                          size: 16,
                          color: hasFile ? const Color(0xFF16A34A) : const Color(0xFFF59E0B),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            ev.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              color: const Color(0xFF334155),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                          decoration: BoxDecoration(
                            color: ev.siteType == 'on_site'
                                ? const Color(0xFFDCFCE7)
                                : const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            ev.siteTypeLabel,
                            style: GoogleFonts.inter(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: ev.siteType == 'on_site'
                                  ? const Color(0xFF15803D)
                                  : const Color(0xFF475569),
                            ),
                          ),
                        ),
                        if (hasFile) ...[
                          const SizedBox(width: 6),
                          Text(
                            fileLabel,
                            style: GoogleFonts.inter(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF16A34A),
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],

        // Notice Box
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFFEFF6FF),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFBFDBFE)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('ℹ️', style: TextStyle(fontSize: 15)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Please review your renewal submission before submitting. Once submitted, it will be transferred directly to IDF Activate review.',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: const Color(0xFF1D4ED8),
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),

        // Submit Button
        SizedBox(
          width: double.infinity,
          height: 48,
          child: ElevatedButton(
            onPressed: _isSubmitting ? null : _showSubmitConfirmationSheet,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryBlue,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
              ),
            ),
            child: Text(
              'Submit Renewal Application',
              style: GoogleFonts.inter(
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        const SizedBox(height: 32),
      ],
    );
  }

  Widget _buildStatusRow(
    String title, {
    required bool isDone,
    VoidCallback? onEdit,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              title,
              style: GoogleFonts.inter(
                fontSize: 13,
                color: const Color(0xFF334155),
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const Icon(
            Icons.check_circle_outline_rounded,
            size: 19,
            color: Color(0xFF16A34A),
          ),
          if (onEdit != null) ...[
            const SizedBox(width: 8),
            InkWell(
              onTap: onEdit,
              borderRadius: BorderRadius.circular(6),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                child: Text(
                  'Edit',
                  style: GoogleFonts.inter(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primaryBlue,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDetailItem(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: GoogleFonts.inter(
            fontSize: 12.5,
            color: const Color(0xFF64748B),
          ),
        ),
        Text(
          value,
          style: GoogleFonts.inter(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
        ),
      ],
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: GoogleFonts.inter(
            fontSize: 12,
            color: const Color(0xFF64748B),
          ),
        ),
        Text(
          value,
          style: GoogleFonts.inter(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
        ),
      ],
    );
  }
}

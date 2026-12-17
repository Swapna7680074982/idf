import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/theme.dart';
import '../../../models/certification_model.dart';
import '../widgets/evidence_upload_tile.dart';

class Step8SupportingDocuments extends StatefulWidget {
  final CertificationApplicationModel model;
  final VoidCallback onContinue;
  final VoidCallback onBack;

  const Step8SupportingDocuments({
    super.key,
    required this.model,
    required this.onContinue,
    required this.onBack,
  });

  @override
  State<Step8SupportingDocuments> createState() =>
      _Step8SupportingDocumentsState();
}

class _Step8SupportingDocumentsState extends State<Step8SupportingDocuments> {
  bool _validationAttempted = false;

  @override
  void initState() {
    super.initState();
    _ensureDefaultSupportingItem();
  }

  void _ensureDefaultSupportingItem() {
    final hasAny =
        widget.model.evidenceItems.any((e) => e.isSupportingMaterial);
    if (!hasAny) {
      widget.model.evidenceItems.add(
        EvidenceItem(
          id: 'supporting_${DateTime.now().millisecondsSinceEpoch}',
          title: 'Supporting Document 1',
          description: '',
          evidenceKind: 'either',
          willUpload: true,
          isSupportingMaterial: true,
          siteType: 'on_site',
        ),
      );
    }
  }

  Widget _buildHeader() {
    return Container(
      width: double.infinity,
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16.0, 6.0, 16.0, 12.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: widget.onBack,
            borderRadius: BorderRadius.circular(20),
            child: Container(
              width: 36,
              height: 36,
              decoration: const BoxDecoration(
                color: Color(0xFFF1F5F9),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.arrow_back_rounded,
                size: 18,
                color: Color(0xFF0F172A),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Supporting Documents',
            style: GoogleFonts.inter(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF0F172A),
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Add supporting documents and choose On Site or Non On Site',
            style: GoogleFonts.inter(
              fontSize: 13,
              color: const Color(0xFF64748B),
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }

  void _addSupportingDocument() {
    final suppCount = widget.model.evidenceItems
        .where((e) => e.isSupportingMaterial)
        .length;
    setState(() {
      widget.model.evidenceItems.add(
        EvidenceItem(
          id: 'supporting_${DateTime.now().millisecondsSinceEpoch}',
          title: 'Supporting Document ${suppCount + 1}',
          description: '',
          evidenceKind: 'either',
          willUpload: true,
          isSupportingMaterial: true,
          siteType: 'on_site',
        ),
      );
    });
  }

  void _handleContinue() {
    final supportingItems = widget.model.evidenceItems
        .where((e) => e.isSupportingMaterial)
        .toList();

    for (var i = 0; i < supportingItems.length; i++) {
      if (supportingItems[i].title.trim().isEmpty) {
        supportingItems[i].title = 'Supporting Document ${i + 1}';
      }
    }

    if (supportingItems.isEmpty ||
        !supportingItems.any((e) => e.willUpload && e.hasAttachments)) {
      setState(() => _validationAttempted = true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Please upload at least one supporting document or photo to continue.',
          ),
          backgroundColor: Color(0xFFEF4444),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final missingAttachments = widget.model.evidenceItems
        .where((e) => e.isSupportingMaterial && e.willUpload && !e.hasAttachments)
        .toList();

    if (missingAttachments.isNotEmpty) {
      setState(() => _validationAttempted = true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            missingAttachments.length == 1
                ? 'Please upload files for "${missingAttachments.first.title}", or remove it.'
                : 'Please upload files for all supporting documents, or remove unused ones.',
          ),
          backgroundColor: const Color(0xFFEF4444),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final missingNonOnSiteLocation = widget.model.evidenceItems.where((e) {
      return e.isSupportingMaterial &&
          e.willUpload &&
          e.siteType == 'non_on_site' &&
          e.manualAddress.trim().isEmpty;
    }).toList();

    if (missingNonOnSiteLocation.isNotEmpty) {
      setState(() => _validationAttempted = true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            missingNonOnSiteLocation.length == 1
                ? 'Please enter an address for "${missingNonOnSiteLocation.first.title}".'
                : 'Please enter an address for all Non On Site supporting documents.',
          ),
          backgroundColor: const Color(0xFFEF4444),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    widget.model.hasEvidenceOption = widget.model.hasAnyEvidenceUploaded;
    widget.onContinue();
  }

  @override
  Widget build(BuildContext context) {
    _ensureDefaultSupportingItem();
    final supportingItems = widget.model.evidenceItems
        .where((e) => e.isSupportingMaterial)
        .toList();

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeader(),
            Expanded(
              child: ListView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16.0, 4.0, 16.0, 16.0),
                children: [
                  Container(
                    margin: const EdgeInsets.only(bottom: 14),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFDBEAFE)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.attach_file_rounded,
                          size: 18,
                          color: Color(0xFF2563EB),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Upload at least one photo or document below. Choose "On Site" to add your current address onto photos, or "Non On Site" to search and enter an address.',
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              color: const Color(0xFF1D4ED8),
                              fontWeight: FontWeight.w500,
                              height: 1.38,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  ...supportingItems.map(
                    (item) => EvidenceUploadTile(
                      item: item,
                      showValidationErrors: _validationAttempted,
                      city: widget.model.city,
                      region: widget.model.regionState,
                      country: widget.model.country,
                      countryCode: widget.model.countryCode,
                      onUpdated: () => setState(() {}),
                      onRemove: supportingItems.length > 1
                          ? () {
                              setState(() {
                                widget.model.evidenceItems.remove(item);
                              });
                            }
                          : null,
                    ),
                  ),

                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: _addSupportingDocument,
                      icon: const Icon(
                        Icons.add_circle_outline_rounded,
                        size: 18,
                        color: AppColors.primaryBlue,
                      ),
                      label: Text(
                        'Add Another Document',
                        style: GoogleFonts.inter(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primaryBlue,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: Colors.white,
                        side: const BorderSide(color: Color(0xFF93C5FD)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 13,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: Container(
        color: Colors.white,
        child: SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 18.0, vertical: 12.0),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(
                top: BorderSide(color: Color(0xFFE2E8F0), width: 1.0),
              ),
              boxShadow: [
                BoxShadow(
                  color: Color(0x0A000000),
                  blurRadius: 8,
                  offset: Offset(0, -3),
                ),
              ],
            ),
            child: SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                onPressed: _handleContinue,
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
          ),
        ),
      ),
    );
  }
}

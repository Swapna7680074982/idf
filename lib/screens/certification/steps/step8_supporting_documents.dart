import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/theme.dart';
import '../../../models/certification_model.dart';
import '../widgets/evidence_upload_tile.dart';
import '../widgets/supporting_material_sheet.dart';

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

  Future<void> _addSupportingDocument() async {
    final suppCount = widget.model.evidenceItems
        .where((e) => e.isSupportingMaterial)
        .length;
    final newItem = await showAddSupportingMaterialSheet(
      context,
      nextIndex: suppCount + 1,
    );
    if (newItem != null && mounted) {
      setState(() {
        widget.model.evidenceItems.add(newItem);
      });
    }
  }

  void _handleContinue() {
    final supportingItems = widget.model.evidenceItems
        .where((e) => e.isSupportingMaterial)
        .toList();

    if (supportingItems.isEmpty ||
        !supportingItems.any((e) => e.willUpload && e.hasAttachments)) {
      setState(() => _validationAttempted = true);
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

    final missingAttachments = widget.model.evidenceItems
        .where((e) => e.isSupportingMaterial && e.willUpload && !e.hasAttachments)
        .toList();

    if (missingAttachments.isNotEmpty) {
      setState(() => _validationAttempted = true);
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

    final missingNonOnSiteLocation = widget.model.evidenceItems.where((e) {
      return e.isSupportingMaterial &&
          e.willUpload &&
          e.siteType == 'non_on_site' &&
          (e.manualAddress.trim().isEmpty ||
              e.manualLatitude == null ||
              e.manualLongitude == null);
    }).toList();

    if (missingNonOnSiteLocation.isNotEmpty) {
      setState(() => _validationAttempted = true);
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

    widget.model.hasEvidenceOption = widget.model.hasAnyEvidenceUploaded;
    widget.onContinue();
  }

  @override
  Widget build(BuildContext context) {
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
                            'Add at least one supporting document or photo here. Choose "On Site" to stamp GPS location onto photos, or "Non On Site" to enter a required address and Lat/Long without modifying the image.',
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

                  if (supportingItems.isEmpty)
                    Container(
                      margin: const EdgeInsets.only(bottom: 14),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 24,
                      ),
                      decoration: BoxDecoration(
                        color: _validationAttempted
                            ? const Color(0xFFFEF2F2)
                            : const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: _validationAttempted
                              ? const Color(0xFFFCA5A5)
                              : const Color(0xFFE2E8F0),
                        ),
                      ),
                      child: Column(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: _validationAttempted
                                  ? const Color(0xFFFEE2E2)
                                  : const Color(0xFFE0F2FE),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              Icons.note_add_outlined,
                              color: _validationAttempted
                                  ? const Color(0xFFDC2626)
                                  : AppColors.primaryBlue,
                              size: 22,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'At least 1 supporting document required',
                            style: GoogleFonts.inter(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: _validationAttempted
                                  ? const Color(0xFF991B1B)
                                  : const Color(0xFF0F172A),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Please add and upload at least one supporting document (certificate, letter, brochure, or venue photo) to continue.',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              color: _validationAttempted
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
                        showValidationErrors: _validationAttempted,
                        onUpdated: () => setState(() {}),
                        onRemove: () {
                          setState(() {
                            widget.model.evidenceItems.remove(item);
                          });
                        },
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
                        supportingItems.isEmpty
                            ? 'Add Supporting Document'
                            : 'Add Another Supporting Document',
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

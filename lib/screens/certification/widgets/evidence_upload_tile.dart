import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/theme.dart';
import '../../../models/certification_model.dart';
import '../../../services/api_config.dart';
import '../../../services/location_photo_service.dart';
import '../../../widgets/address_autocomplete_field.dart';

class EvidenceUploadTile extends StatefulWidget {
  final EvidenceItem item;
  final VoidCallback onUpdated;
  final VoidCallback? onRemove;
  final bool showValidationErrors;
  final String? city;
  final String? region;
  final String? country;
  final String? countryCode;

  const EvidenceUploadTile({
    super.key,
    required this.item,
    required this.onUpdated,
    this.onRemove,
    this.showValidationErrors = false,
    this.city,
    this.region,
    this.country,
    this.countryCode,
  });

  @override
  State<EvidenceUploadTile> createState() => _EvidenceUploadTileState();
}

class _EvidenceUploadTileState extends State<EvidenceUploadTile> {
  static bool _isPickingGlobal = false;
  late final TextEditingController _titleController;
  bool _isLoadingGallery = false;
  bool _isLoadingCamera = false;
  bool _isLoadingFiles = false;
  bool _isStampingLocation = false;
  String? _loadingStatusText;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.item.title);
  }

  @override
  void didUpdateWidget(covariant EvidenceUploadTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item != widget.item &&
        _titleController.text != widget.item.title) {
      _titleController.text = widget.item.title;
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  bool get _isLoadingAny =>
      _isLoadingGallery ||
      _isLoadingCamera ||
      _isLoadingFiles ||
      _isStampingLocation;

  bool _isImageFile(String fileName) {
    final lower = fileName.toLowerCase();
    return lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.png') ||
        lower.endsWith('.webp') ||
        lower.endsWith('.heic');
  }

  Future<void> _attachPickedFile(
    BuildContext context, {
    required String filePath,
    required String fileName,
  }) async {
    final item = widget.item;
    if (item.isSupportingMaterial && _isImageFile(fileName) && item.shouldStampGps) {
      if (mounted) {
        setState(() {
          _isStampingLocation = true;
          _loadingStatusText = 'Fetching location address...';
        });
      }
      try {
        final stamped = await LocationPhotoService.stampPhotoWithCurrentLocation(
          originalFile: File(filePath),
          siteType: item.siteType,
        );
        item.addAttachment(
          filePath: stamped.filePath,
          fileName: stamped.fileName,
          capturedAt: stamped.capturedAt,
          locationAddress: stamped.fullAddress,
          siteType: item.siteType,
        );
        widget.onUpdated();
      } on LocationFetchException catch (e) {
        if (context.mounted) {
          await _handleLocationFailure(
            context,
            error: e.message,
            filePath: filePath,
            fileName: fileName,
          );
        }
      } catch (e) {
        if (context.mounted) {
          await _handleLocationFailure(
            context,
            error: 'Could not fetch location address: $e',
            filePath: filePath,
            fileName: fileName,
          );
        }
      } finally {
        if (mounted) {
          setState(() {
            _isStampingLocation = false;
            _loadingStatusText = null;
          });
        }
      }
    } else {
      item.addAttachment(
        filePath: filePath,
        fileName: fileName,
        siteType: item.isSupportingMaterial ? item.siteType : null,
        locationAddress: item.isSupportingMaterial && item.manualAddress.trim().isNotEmpty
            ? item.manualAddress.trim()
            : null,
      );
      widget.onUpdated();
    }
  }

  Future<void> _handleLocationFailure(
    BuildContext context, {
    required String error,
    required String filePath,
    required String fileName,
  }) async {
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(Icons.location_off_rounded, color: Color(0xFFDC2626), size: 22),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Location Unavailable',
                style: GoogleFonts.inter(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF0F172A),
                ),
              ),
            ),
          ],
        ),
        content: Text(
          '$error\n\nOn Site photos require location access to show the address on the photo. You can retry or switch this item to Non On Site.',
          style: GoogleFonts.inter(
            fontSize: 12.5,
            color: const Color(0xFF475569),
            height: 1.4,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'cancel'),
            child: Text(
              'Cancel',
              style: GoogleFonts.inter(color: const Color(0xFF64748B)),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'non_on_site'),
            child: Text(
              'Save as Non On Site',
              style: GoogleFonts.inter(
                fontWeight: FontWeight.w600,
                color: const Color(0xFF475569),
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, 'retry'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryBlue,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            child: Text('Retry', style: GoogleFonts.inter(fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );

    if (!context.mounted) return;
    if (choice == 'retry') {
      await _attachPickedFile(context, filePath: filePath, fileName: fileName);
    } else if (choice == 'non_on_site') {
      widget.item.switchSiteType('non_on_site');
      widget.item.addAttachment(
        filePath: filePath,
        fileName: fileName,
        siteType: 'non_on_site',
      );
      widget.onUpdated();
    }
  }

  Future<void> _pickCamera(BuildContext context) async {
    if (_isPickingGlobal || _isLoadingAny) return;
    _isPickingGlobal = true;
    setState(() {
      _isLoadingCamera = true;
      _loadingStatusText = 'Opening camera... Please wait';
    });
    final messenger = ScaffoldMessenger.of(context);
    try {
      final picker = ImagePicker();
      final XFile? file = await picker.pickImage(
        source: ImageSource.camera,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
      );

      if (file != null && context.mounted) {
        setState(() => _isLoadingCamera = false);
        await _attachPickedFile(
          context,
          filePath: file.path,
          fileName: file.name,
        );
      }
    } on PlatformException catch (e) {
      if (e.code == 'already_active') return;
      if (mounted) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Could not access camera. Please check camera permissions.'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Could not open camera. Please try again.'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } finally {
      _isPickingGlobal = false;
      if (mounted) {
        setState(() {
          _isLoadingCamera = false;
          _loadingStatusText = null;
        });
      }
    }
  }

  Future<void> _pickGallery(BuildContext context) async {
    if (_isPickingGlobal || _isLoadingAny) return;
    _isPickingGlobal = true;
    setState(() {
      _isLoadingGallery = true;
      _loadingStatusText = 'Loading image from gallery... Please wait';
    });
    final messenger = ScaffoldMessenger.of(context);
    try {
      final picker = ImagePicker();
      final List<XFile> files = await picker.pickMultiImage(
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
      );

      if (files.isNotEmpty && context.mounted) {
        setState(() => _isLoadingGallery = false);
        for (final file in files) {
          if (!context.mounted) break;
          await _attachPickedFile(
            context,
            filePath: file.path,
            fileName: file.name,
          );
        }
      }
    } on PlatformException catch (e) {
      if (e.code == 'already_active') return;

      // Fallback to single image pick for devices without multi-picker support
      try {
        final picker = ImagePicker();
        final XFile? file = await picker.pickImage(
          source: ImageSource.gallery,
          maxWidth: 1600,
          maxHeight: 1600,
          imageQuality: 85,
        );
        if (file != null && context.mounted) {
          setState(() => _isLoadingGallery = false);
          await _attachPickedFile(
            context,
            filePath: file.path,
            fileName: file.name,
          );
        }
      } catch (_) {
        if (mounted) {
          messenger.showSnackBar(
            const SnackBar(
              content: Text('Could not access gallery. Please check photo permissions in settings.'),
              backgroundColor: Colors.redAccent,
            ),
          );
        }
      }
    } catch (_) {
      if (mounted) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Could not open gallery. Please try again.'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } finally {
      _isPickingGlobal = false;
      if (mounted) {
        setState(() {
          _isLoadingGallery = false;
          _loadingStatusText = null;
        });
      }
    }
  }

  Future<void> _pickFiles(BuildContext context) async {
    if (_isPickingGlobal || _isLoadingAny) return;
    _isPickingGlobal = true;
    setState(() {
      _isLoadingFiles = true;
      _loadingStatusText = 'Selecting files... Please wait';
    });
    final messenger = ScaffoldMessenger.of(context);
    try {
      final List<PlatformFile> files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'doc', 'docx', 'jpg', 'jpeg', 'png'],
      );

      if (files.isNotEmpty && context.mounted) {
        setState(() => _isLoadingFiles = false);
        for (final file in files) {
          if (file.path != null && context.mounted) {
            await _attachPickedFile(
              context,
              filePath: file.path!,
              fileName: file.name,
            );
          }
        }
      }
    } on PlatformException catch (e) {
      if (e.code == 'already_active') return;
      if (mounted) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Could not access files. Please check storage permissions in settings.'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Could not select files. Please try again.'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } finally {
      _isPickingGlobal = false;
      if (mounted) {
        setState(() {
          _isLoadingFiles = false;
          _loadingStatusText = null;
        });
      }
    }
  }

  void _showImagePreview(BuildContext context, EvidenceAttachment att, String name) {
    final hasLocalFile = att.filePath != null &&
        att.filePath!.isNotEmpty &&
        File(att.filePath!).existsSync();
    final remoteUrl = (att.fileUrl != null && att.fileUrl!.isNotEmpty)
        ? (ApiConfig.resolveImageUrl(att.fileUrl!) ?? att.fileUrl!)
        : null;

    if (!hasLocalFile && remoteUrl == null) return;

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, color: Colors.white, size: 26),
                  onPressed: () => Navigator.of(ctx).pop(),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Flexible(
              fit: FlexFit.loose,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.of(context).size.height * 0.74,
                  ),
                  color: Colors.black,
                  child: InteractiveViewer(
                    child: hasLocalFile
                        ? Image.file(File(att.filePath!), fit: BoxFit.contain)
                        : Image.network(remoteUrl!, fit: BoxFit.contain),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  IconData _getAttachmentIcon(String fileName) {
    final lower = fileName.toLowerCase();
    if (lower.endsWith('.pdf')) {
      return Icons.picture_as_pdf_rounded;
    } else if (lower.endsWith('.doc') || lower.endsWith('.docx')) {
      return Icons.description_rounded;
    }
    return Icons.image_rounded;
  }

  Color _getAttachmentTextColor(String fileName) {
    final lower = fileName.toLowerCase();
    if (lower.endsWith('.pdf')) {
      return const Color(0xFFDC2626);
    } else if (lower.endsWith('.doc') || lower.endsWith('.docx')) {
      return const Color(0xFF2563EB);
    }
    return const Color(0xFF15803D);
  }

  Color _getAttachmentBgColor(String fileName) {
    final lower = fileName.toLowerCase();
    if (lower.endsWith('.pdf')) {
      return const Color(0xFFFEF2F2);
    } else if (lower.endsWith('.doc') || lower.endsWith('.docx')) {
      return const Color(0xFFEFF6FF);
    }
    return const Color(0xFFF0FDF4);
  }

  Color _getAttachmentBorderColor(String fileName) {
    final lower = fileName.toLowerCase();
    if (lower.endsWith('.pdf')) {
      return const Color(0xFFFECACA);
    } else if (lower.endsWith('.doc') || lower.endsWith('.docx')) {
      return const Color(0xFFBFDBFE);
    }
    return const Color(0xFFBBF7D0);
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final attachments = item.attachments;
    final hasAttachments = attachments.isNotEmpty;
    if ((hasAttachments || item.isSupportingMaterial) && !item.willUpload) {
      item.willUpload = true;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: hasAttachments
              ? AppColors.primaryBlue.withAlpha(90)
              : const Color(0xFFE2E8F0),
          width: 1.1,
        ),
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
          // Title + Badges
          if (item.isSupportingMaterial) ...[
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE0F2FE),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Supporting Document',
                    style: GoogleFonts.inter(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF0369A1),
                    ),
                  ),
                ),
                const Spacer(),
                if (hasAttachments)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFFDCFCE7),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '${attachments.length} ${attachments.length == 1 ? 'file' : 'files'}',
                      style: GoogleFonts.inter(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF16A34A),
                      ),
                    ),
                  ),
                if (widget.onRemove != null) ...[
                  const SizedBox(width: 6),
                  InkWell(
                    onTap: _isLoadingAny ? null : widget.onRemove,
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF2F2),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(
                        Icons.delete_outline_rounded,
                        size: 16,
                        color: Color(0xFFDC2626),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'Document Name',
              style: GoogleFonts.inter(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF334155),
              ),
            ),
            const SizedBox(height: 5),
            TextField(
              controller: _titleController,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (val) => item.title = val,
              style: GoogleFonts.inter(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
              decoration: InputDecoration(
                hintText: 'e.g. Facility Photo, Policy PDF',
                hintStyle: GoogleFonts.inter(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w400,
                  color: const Color(0xFF94A3B8),
                ),
                filled: true,
                fillColor: const Color(0xFFF8FAFC),
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 11,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(
                    color: AppColors.primaryBlue,
                    width: 1.4,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),
          ] else ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    item.title,
                    style: GoogleFonts.inter(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                if (item.isRequired)
                  Container(
                    margin: const EdgeInsets.only(right: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEE2E2),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      'Required',
                      style: GoogleFonts.inter(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFFEF4444),
                      ),
                    ),
                  ),
                if (hasAttachments)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFFDCFCE7),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '${attachments.length} ${attachments.length == 1 ? 'file' : 'files'}',
                      style: GoogleFonts.inter(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF16A34A),
                      ),
                    ),
                  ),
                if (widget.onRemove != null) ...[
                  const SizedBox(width: 6),
                  InkWell(
                    onTap: _isLoadingAny ? null : widget.onRemove,
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF2F2),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(
                        Icons.delete_outline_rounded,
                        size: 16,
                        color: Color(0xFFDC2626),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 4),

            // Description
            if (item.description.isNotEmpty)
              Text(
                item.description,
                style: GoogleFonts.inter(
                  fontSize: 12,
                  color: const Color(0xFF64748B),
                ),
              ),
          ],

          // Yes / No Option (shown for standard requirement items, hidden for user-added supporting material)
          if (!item.isSupportingMaterial)
            Container(
              margin: const EdgeInsets.only(top: 10, bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Upload evidence for this?',
                      style: GoogleFonts.inter(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF334155),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Yes Option
                  InkWell(
                    onTap: _isLoadingAny
                        ? null
                        : () {
                            item.willUpload = true;
                            widget.onUpdated();
                          },
                    borderRadius: BorderRadius.circular(8),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: item.willUpload ? const Color(0xFFEFF6FF) : Colors.white,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: item.willUpload ? AppColors.primaryBlue : const Color(0xFFCBD5E1),
                          width: item.willUpload ? 1.6 : 1.0,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            item.willUpload ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
                            size: 14,
                            color: item.willUpload ? AppColors.primaryBlue : const Color(0xFF94A3B8),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Yes',
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              fontWeight: item.willUpload ? FontWeight.w700 : FontWeight.w500,
                              color: item.willUpload ? AppColors.primaryBlue : const Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  // No Option
                  InkWell(
                    onTap: _isLoadingAny
                        ? null
                        : () {
                            item.willUpload = false;
                            item.attachments.clear();
                            widget.onUpdated();
                          },
                    borderRadius: BorderRadius.circular(8),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: !item.willUpload ? const Color(0xFFF1F5F9) : Colors.white,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: !item.willUpload ? const Color(0xFF64748B) : const Color(0xFFCBD5E1),
                          width: !item.willUpload ? 1.6 : 1.0,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            !item.willUpload ? Icons.cancel_rounded : Icons.radio_button_unchecked,
                            size: 14,
                            color: !item.willUpload ? const Color(0xFF475569) : const Color(0xFF94A3B8),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'No',
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              fontWeight: !item.willUpload ? FontWeight.w700 : FontWeight.w500,
                              color: !item.willUpload ? const Color(0xFF1E293B) : const Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

          if (item.willUpload) ...[
            if (item.isSupportingMaterial) ...[
              const SizedBox(height: 8),
              // On Site vs Non On Site selector (only for Supporting Materials)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Location Type',
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF334155),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: _buildSiteChoiceBox(
                            label: 'On Site',
                            subtitle: 'Adds address on photo',
                            icon: Icons.location_on_rounded,
                            isSelected: item.siteType == 'on_site',
                            selectedColor: const Color(0xFF16A34A),
                            selectedBg: const Color(0xFFF0FDF4),
                            onTap: () {
                              if (item.siteType == 'on_site') return;
                              item.switchSiteType('on_site');
                              widget.onUpdated();
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _buildSiteChoiceBox(
                            label: 'Non On Site',
                            subtitle: 'Enter address manually',
                            icon: Icons.public_rounded,
                            isSelected: item.siteType == 'non_on_site',
                            selectedColor: AppColors.primaryBlue,
                            selectedBg: const Color(0xFFEFF6FF),
                            onTap: () {
                              if (item.siteType == 'non_on_site') return;
                              item.switchSiteType('non_on_site');
                              widget.onUpdated();
                            },
                          ),
                        ),
                      ],
                    ),
                    if (item.siteType == 'non_on_site') ...[
                      const SizedBox(height: 10),
                      Builder(
                        builder: (context) {
                          final addrEmpty = item.manualAddress.trim().isEmpty;
                          final addrError = (widget.showValidationErrors && addrEmpty)
                              ? 'Please enter an address for Non On Site.'
                              : null;

                          return AddressAutocompleteField(
                            key: ValueKey('addr_${item.id}_${item.siteType}'),
                            initialAddress: item.manualAddress,
                            label: 'Address *',
                            hintText: 'Search address or area...',
                            errorText: addrError,
                            city: widget.city,
                            region: widget.region,
                            country: widget.country,
                            countryCode: widget.countryCode,
                            onChanged: (val) {
                              item.manualAddress = val;
                              for (final att in item.attachments) {
                                if ((att.siteType ?? item.siteType) ==
                                    'non_on_site') {
                                  att.locationAddress =
                                      val.trim().isNotEmpty ? val.trim() : null;
                                }
                              }
                            },
                            onPlaceSelected: (addr, details) {
                              item.manualAddress = addr;
                              for (final att in item.attachments) {
                                if ((att.siteType ?? item.siteType) ==
                                    'non_on_site') {
                                  att.locationAddress =
                                      addr.trim().isNotEmpty ? addr.trim() : null;
                                }
                              }
                              widget.onUpdated();
                            },
                          );
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ],

            const SizedBox(height: 10),

            // List of Attached Documents / Stamped Photos
            if (hasAttachments) ...[
              ...attachments.asMap().entries.map((entry) {
                final index = entry.key;
                final att = entry.value;
                final name = (att.fileName != null && att.fileName!.isNotEmpty)
                    ? att.fileName!
                    : ((att.fileUrl != null && att.fileUrl!.isNotEmpty)
                        ? att.fileUrl!.split('/').last
                        : 'Attachment ${index + 1}');
                final isImg = _isImageFile(name) ||
                    (att.fileUrl != null && _isImageFile(att.fileUrl!));
                final hasLocalImg = isImg &&
                    att.filePath != null &&
                    att.filePath!.isNotEmpty &&
                    File(att.filePath!).existsSync();
                final hasRemoteImg = isImg &&
                    att.fileUrl != null &&
                    att.fileUrl!.isNotEmpty;

                return InkWell(
                  onTap: isImg ? () => _showImagePreview(context, att, name) : null,
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    margin: const EdgeInsets.only(bottom: 8),
                    decoration: BoxDecoration(
                      color: _getAttachmentBgColor(name),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: _getAttachmentBorderColor(name)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (item.isSupportingMaterial &&
                            (att.siteType ?? item.siteType) == 'on_site' &&
                            (att.locationAddress ?? '').trim().isNotEmpty) ...[
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                            margin: const EdgeInsets.only(bottom: 6),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF0FDF4),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: const Color(0xFFBBF7D0)),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.location_on_rounded,
                                  size: 13,
                                  color: Color(0xFF16A34A),
                                ),
                                const SizedBox(width: 5),
                                Expanded(
                                  child: Text(
                                    att.locationAddress!.trim(),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.inter(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w600,
                                      color: const Color(0xFF15803D),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        Row(
                          children: [
                            if (hasLocalImg || hasRemoteImg)
                              ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: SizedBox(
                                  width: 42,
                                  height: 42,
                                  child: hasLocalImg
                                      ? Image.file(
                                          File(att.filePath!),
                                          fit: BoxFit.cover,
                                        )
                                      : Image.network(
                                          ApiConfig.resolveImageUrl(att.fileUrl!) ?? att.fileUrl!,
                                          fit: BoxFit.cover,
                                        ),
                                ),
                              )
                            else
                              Icon(
                                _getAttachmentIcon(name),
                                size: 20,
                                color: _getAttachmentTextColor(name),
                              ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.inter(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: _getAttachmentTextColor(name),
                                    ),
                                  ),
                                  if (item.isSupportingMaterial &&
                                      (att.siteType ?? item.siteType) == 'non_on_site' &&
                                      (att.locationAddress ?? item.manualAddress).isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 2),
                                      child: Text(
                                        'Non On Site • ${att.locationAddress ?? item.manualAddress}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: GoogleFonts.inter(
                                          fontSize: 10,
                                          color: const Color(0xFF475569),
                                        ),
                                      ),
                                    )
                                  else if (isImg)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 2),
                                      child: Text(
                                        item.isSupportingMaterial
                                            ? '${(att.siteType ?? item.siteType) == 'non_on_site' ? 'Non On Site' : 'On Site'} • Tap to preview'
                                            : 'Tap to preview',
                                        style: GoogleFonts.inter(
                                          fontSize: 10,
                                          color: const Color(0xFF64748B),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 6),
                            InkWell(
                              onTap: () {
                                item.removeAttachmentAt(index);
                                widget.onUpdated();
                              },
                              child: Container(
                                padding: const EdgeInsets.all(2),
                                decoration: BoxDecoration(
                                  color: Colors.black.withAlpha(12),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.close_rounded,
                                  size: 15,
                                  color: Color(0xFF475569),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              }),
              const SizedBox(height: 4),
            ],

            // Active loading banner while picker or GPS stamping is running
            if (_isLoadingAny) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFBFDBFE)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.primaryBlue,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        _loadingStatusText ??
                            (_isLoadingGallery
                                ? 'Loading image from gallery... Please wait'
                                : _isLoadingCamera
                                    ? 'Opening camera... Please wait'
                                    : _isStampingLocation
                                        ? 'Fetching GPS location & adding map stamp...'
                                        : 'Selecting files... Please wait'),
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primaryBlue,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            // Action Buttons: [ + Camera ]  [ + Gallery ]  [ + Files ]
            Row(
              children: [
                Expanded(
                  child: _buildActionButton(
                    icon: Icons.camera_alt_outlined,
                    label: 'Camera',
                    isLoading: _isLoadingCamera || _isStampingLocation,
                    onTap: () => _pickCamera(context),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildActionButton(
                    icon: Icons.photo_library_outlined,
                    label: 'Gallery',
                    isLoading: _isLoadingGallery,
                    onTap: () => _pickGallery(context),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildActionButton(
                    icon: Icons.description_outlined,
                    label: 'Files',
                    isLoading: _isLoadingFiles,
                    onTap: () => _pickFiles(context),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Upload multiple photos, PDFs, or Word documents (.doc, .docx)',
              style: GoogleFonts.inter(
                fontSize: 11,
                color: const Color(0xFF94A3B8),
              ),
            ),
          ] else ...[
            const SizedBox(height: 4),
            Row(
              children: [
                const Icon(Icons.info_outline_rounded, size: 13, color: Color(0xFF94A3B8)),
                const SizedBox(width: 5),
                Text(
                  'Upload skipped for this item.',
                  style: GoogleFonts.inter(
                    fontSize: 11.5,
                    color: const Color(0xFF94A3B8),
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSiteChoiceBox({
    required String label,
    required String subtitle,
    required IconData icon,
    required bool isSelected,
    required Color selectedColor,
    required Color selectedBg,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: _isLoadingAny ? null : onTap,
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        decoration: BoxDecoration(
          color: isSelected ? selectedBg : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected ? selectedColor : const Color(0xFFCBD5E1),
            width: isSelected ? 1.6 : 1.0,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  icon,
                  size: 15,
                  color: isSelected ? selectedColor : const Color(0xFF64748B),
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: isSelected ? selectedColor : const Color(0xFF1E293B),
                    ),
                  ),
                ),
                Icon(
                  isSelected
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked,
                  size: 15,
                  color: isSelected ? selectedColor : const Color(0xFF94A3B8),
                ),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                fontSize: 10.5,
                color: isSelected ? selectedColor.withAlpha(220) : const Color(0xFF64748B),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool isLoading = false,
  }) {
    return InkWell(
      onTap: _isLoadingAny ? null : onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
        decoration: BoxDecoration(
          color: isLoading ? const Color(0xFFE0F2FE) : const Color(0xFFEFF6FF),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isLoading ? AppColors.primaryBlue : const Color(0xFFDBEAFE),
            width: isLoading ? 1.4 : 1.0,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (isLoading) ...[
              const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.primaryBlue,
                ),
              ),
              const SizedBox(width: 6),
            ] else ...[
              Icon(
                icon,
                size: 16,
                color: AppColors.primaryBlue,
              ),
              const SizedBox(width: 5),
            ],
            Flexible(
              child: Text(
                isLoading ? 'Loading...' : label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: isLoading ? AppColors.primaryBlue : const Color(0xFF1E293B),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

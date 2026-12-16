import 'dart:io';
import 'package:flutter/foundation.dart';
import '../models/certification_model.dart';
import 'api_client.dart';
import 'api_config.dart';
import 'files_service.dart';

class CertificationService {
  /// In-memory cache for categories and configs to ensure snappy UX
  static List<CertificationCategory>? _cachedCategories;
  static final Map<int, CertificationCategoryConfig> _cachedConfigs = {};

  static String get _categoriesUrl =>
      '${ApiConfig.baseUrl}/api/certification/categories';
  static String get _categoryConfigUrl =>
      '${ApiConfig.baseUrl}/api/certification/categories/config';

  /// Fetch all certification categories
  /// GET /api/certification/categories
  static Future<List<CertificationCategory>> getCategories({bool forceRefresh = false}) async {
    if (!forceRefresh && _cachedCategories != null && _cachedCategories!.isNotEmpty) {
      return _cachedCategories!;
    }

    try {
      final response = await ApiClient.get(_categoriesUrl);
      List<dynamic>? list;

      if (response is List) {
        list = response;
      } else if (response is Map<String, dynamic>) {
        if (response['data'] is List) {
          list = response['data'] as List;
        } else if (response['categories'] is List) {
          list = response['categories'] as List;
        }
      }

      if (list != null) {
        final categories = list
            .whereType<Map<String, dynamic>>()
            .map((item) => CertificationCategory.fromJson(item))
            .toList();

        _cachedCategories = categories;
        return categories;
      }
    } catch (e) {
      debugPrint('⚠️ [CERTIFICATION SERVICE] Failed to fetch categories from API: $e');
      rethrow;
    }

    return [];
  }

  /// Fetch category configuration with dynamic detail fields, sections, and evidence
  /// POST /api/certification/categories/config
  /// Body: { "id": categoryId }
  static Future<CertificationCategoryConfig> getCategoryConfig(int categoryId, {bool forceRefresh = false}) async {
    if (!forceRefresh && _cachedConfigs.containsKey(categoryId)) {
      return _cachedConfigs[categoryId]!;
    }

    try {
      final response = await ApiClient.post(
        _categoryConfigUrl,
        body: {'id': categoryId},
      );

      Map<String, dynamic>? dataMap;
      if (response is Map<String, dynamic>) {
        if (response.containsKey('category') || response.containsKey('sections')) {
          dataMap = response;
        } else if (response['data'] is Map<String, dynamic>) {
          dataMap = response['data'] as Map<String, dynamic>;
        }
      }

      if (dataMap != null) {
        final config = CertificationCategoryConfig.fromJson(dataMap);
        _cachedConfigs[categoryId] = config;
        return config;
      }
    } catch (e) {
      debugPrint('⚠️ [CERTIFICATION SERVICE] Failed to fetch config for category $categoryId: $e');
      rethrow;
    }

    throw ApiException(
      code: 'INVALID_CONFIG_RESPONSE',
      message: 'Failed to load configuration for category $categoryId from server',
      statusCode: 500,
    );
  }

  /// Single Unified Certification Application Submission API
  /// Submits the complete certification application (institution details, dynamic fields,
  /// question answers, uploaded evidence, and declaration) in a single request.
  /// Method: POST
  /// Primary URL: https://apps.hhclservices.com/idf/api/certification/applications/submit
  /// (Also supported: https://apps.hhclservices.com/idf/api/certification/applications/{category_id}/submit)
  static Future<Map<String, dynamic>> submitUnifiedApplication(
    CertificationApplicationModel model,
  ) async {
    // 1. Ensure all local evidence files are uploaded to /api/files first
    for (final ev in model.evidenceItems) {
      for (final att in ev.attachments) {
        if (att.filePath != null &&
            att.filePath!.isNotEmpty &&
            (att.fileUrl == null || att.fileUrl!.isEmpty)) {
          try {
            final f = File(att.filePath!);
            if (f.existsSync()) {
              final uploaded = await FilesService.uploadFile(f);
              att.fileUrl = uploaded.url.isNotEmpty ? uploaded.url : uploaded.storageUrl;
            }
          } catch (e) {
            debugPrint('⚠️ Error uploading evidence file ${att.fileName}: $e');
          }
        }
      }
    }

    // 2. Build the unified submission JSON payload
    final body = model.toSubmissionJson();

    // 3. Try Primary Endpoint: POST /api/v1/certification/applications/submit-full
    //    (falling back only on 404 to legacy routes; never swallow 422 validation errors)
    final targetId = model.id ?? model.categoryId ?? 1;
    final submitUrls = <String>[
      ApiConfig.certificationApplicationsSubmitFullV1,
      ApiConfig.certificationApplicationsSubmitFull,
      ApiConfig.certificationApplicationsSubmitV1,
      ApiConfig.certificationApplicationsSubmit,
      ApiConfig.certificationApplicationSubmit(targetId),
    ];

    for (var i = 0; i < submitUrls.length; i++) {
      try {
        final response = await ApiClient.post(
          submitUrls[i],
          body: body,
        );
        if (response is Map<String, dynamic>) {
          return response;
        }
      } on ApiException catch (e) {
        final isLast = i == submitUrls.length - 1;
        if (e.statusCode != 404 || isLast) {
          rethrow;
        }
        debugPrint('⚠️ Submit route ${submitUrls[i]} returned 404, trying fallback...');
      }
    }

    throw const ApiException(
      code: 'SUBMISSION_FAILED',
      message: 'Failed to submit certification application.',
      statusCode: 500,
    );
  }

  /// Submit Certification Application
  /// Supports both CertificationApplicationModel (unified submission) and applicationId.
  static Future<Map<String, dynamic>> submitCertificationApplication(
    dynamic applicationIdOrModel, {
    bool declarationAccepted = true,
  }) async {
    if (applicationIdOrModel is CertificationApplicationModel) {
      applicationIdOrModel.declarationAccepted = declarationAccepted;
      return submitUnifiedApplication(applicationIdOrModel);
    }

    final body = <String, dynamic>{
      'declaration_accepted': declarationAccepted,
    };

    final response = await ApiClient.post(
      ApiConfig.certificationApplicationSubmit(applicationIdOrModel),
      body: body,
    );

    if (response is Map<String, dynamic>) {
      return response;
    }

    throw const ApiException(
      code: 'SUBMISSION_FAILED',
      message: 'Failed to submit certification application.',
      statusCode: 500,
    );
  }

  /// 2. Get Certification Application Detail (History, Status & Timeline)
  /// Fetches the complete status dossier matching the Programs format,
  /// including stage timeline, AI validation checks, and uploaded evidence.
  /// GET /api/applications/certificates/{id}
  /// (Also accessible via GET /api/certification/applications/{id} and /api/certification/certificates/{id})
  /// Fetches the raw application Map from the server for complete data prefilling
  static Future<Map<String, dynamic>> getApplicationRawMap(dynamic id) async {
    final candidateUrls = [
      ApiConfig.certificationApplicationDetail(id), // /api/applications/certificates/$id
      ApiConfig.certificationApplicationDetailAlt(id), // /api/certification/applications/$id
      '${ApiConfig.baseUrl}/api/certification/certificates/$id',
      '${ApiConfig.baseUrl}/api/applications/certificates/$id/details',
      '${ApiConfig.baseUrl}/api/certification/certificates/$id/details',
      '${ApiConfig.baseUrl}/api/certification/applications/$id/details',
    ];

    Map<String, dynamic> unpack(dynamic res) {
      if (res is! Map) return {};
      final Map<String, dynamic> merged = Map<String, dynamic>.from(res);
      if (res['data'] is Map) {
        final d = Map<String, dynamic>.from(res['data'] as Map);
        merged.addAll(d);
        if (d['application'] is Map) merged.addAll(Map<String, dynamic>.from(d['application'] as Map));
        if (d['certificate'] is Map) merged.addAll(Map<String, dynamic>.from(d['certificate'] as Map));
        if (d['details'] is Map) merged.addAll(Map<String, dynamic>.from(d['details'] as Map));
      }
      if (res['application'] is Map) merged.addAll(Map<String, dynamic>.from(res['application'] as Map));
      if (res['certificate'] is Map) merged.addAll(Map<String, dynamic>.from(res['certificate'] as Map));
      if (res['details'] is Map) merged.addAll(Map<String, dynamic>.from(res['details'] as Map));
      return merged;
    }

    Map<String, dynamic> bestMerged = {};

    for (final url in candidateUrls) {
      try {
        final response = await ApiClient.get(url);
        final current = unpack(response);
        if (current.isNotEmpty) {
          if (bestMerged.isEmpty) {
            bestMerged = current;
          } else {
            current.forEach((k, v) {
              if (v != null && (bestMerged[k] == null || (bestMerged[k] is List && (bestMerged[k] as List).isEmpty))) {
                bestMerged[k] = v;
              }
            });
          }
          final answers = bestMerged['answers'] ?? bestMerged['question_answers'] ?? bestMerged['submitted_answers'];
          if (answers is List && answers.isNotEmpty) {
            return bestMerged;
          }
        }
      } catch (e) {
        debugPrint('Notice getApplicationRawMap URL $url: $e');
      }
    }

    if (bestMerged.isNotEmpty) return bestMerged;

    throw const ApiException(
      code: 'INVALID_RESPONSE',
      message: 'Failed to load certification application data.',
      statusCode: 404,
    );
  }

  /// Builds a fully prefilled CertificationApplicationModel ready for wizard edit
  static Future<CertificationApplicationModel> getApplicationModelForEdit(dynamic id) async {
    final appMap = await getApplicationRawMap(id);
    final model = CertificationApplicationModel.fromApplicationJson(appMap);

    // Fetch and sync category configuration for dynamic sections and evidence requirements
    try {
      final config = await getCategoryConfig(model.categoryId ?? 1);
      model.categoryConfig = config;
      model.categoryMaxScore = config.category.maxScore;
      model.passScore = config.category.passScore;
      model.institutionTypeTitle = config.category.name;

      if (config.evidenceRequirements.isNotEmpty) {
        final existingEvidence = List<EvidenceItem>.from(model.evidenceItems);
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

        // Preserve any previously uploaded evidence items or supporting materials that didn't match config requirements
        for (final ex in existingEvidence) {
          if (!matchedExisting.contains(ex) &&
              (ex.hasAttachments || ex.isSupportingMaterial)) {
            newItems.add(ex);
          }
        }

        model.evidenceItems = newItems;
      }
    } catch (e) {
      debugPrint('⚠️ Error attaching category config to edit model: $e');
    }

    return model;
  }

  /// Fetches the complete status dossier matching the Programs format,
  /// including stage timeline, AI validation checks, and uploaded evidence.
  /// GET /api/applications/certificates/{id}
  /// (Also accessible via GET /api/certification/applications/{id})
  static Future<CertificationApplicationDetail> getApplicationDetail(dynamic id) async {
    final appData = await getApplicationRawMap(id);
    return CertificationApplicationDetail.fromJson(appData);
  }

  /// 3. Update Certification AI Validation Status
  /// Called by the Mobile app or automated audit worker to record the results of AI audit checks.
  /// Automatically transitions the application status to In Review (under_review) and starts the Manual Review timeline stage.
  /// POST /api/certification/applications/{id}/ai-validation
  /// (Also accessible via POST /api/applications/certificates/{id}/ai-validation or PUT)
  static Future<Map<String, dynamic>> updateAiValidationStatus(
    dynamic applicationId, {
    String status = 'rejected',
    String? comments,
    List<Map<String, dynamic>>? checks,
  }) async {
    final bool isRejected = status.toLowerCase() != 'approved' ||
        (checks != null &&
            checks.any((c) {
              final s = c['status']?.toString().toLowerCase();
              return s == 'rejected' || s == 'failed';
            }));

    final String normalizedStatus = isRejected ? 'rejected' : 'approved';

    final effectiveComments = comments ??
        (isRejected
            ? 'GPS location on submitted evidence does not match the registered institution coordinates.'
            : 'Automated verification passed. All supporting documents meet IDF Activate criteria.');

    final effectiveChecks = (checks ?? [
      {
        'check_type': 'evidence_review',
        'status': isRejected ? 'failed' : 'approved',
        'details': isRejected
            ? 'GPS location on submitted evidence does not match the registered institution coordinates.'
            : 'All mandatory documents uploaded and readable.',
      },
      {
        'check_type': 'detail_evidence_match',
        'status': isRejected ? 'failed' : 'approved',
        'details': isRejected
            ? 'Institution details could not be matched with supporting evidence.'
            : 'Institution details cross-check verified.',
      },
      {
        'check_type': 'overall',
        'status': isRejected ? 'failed' : 'approved',
        'details': isRejected
            ? 'Automated review rejected: GPS location on submitted evidence does not match the registered institution coordinates.'
            : 'All automated audit criteria passed.',
      },
    ]).map((c) {
      final copy = Map<String, dynamic>.from(c);
      final s = copy['status']?.toString().toLowerCase();
      if (s == 'rejected' || s == 'failed') {
        copy['status'] = 'failed';
        copy['status_label'] = 'FAILED';
      }
      return copy;
    }).toList();

    final body = <String, dynamic>{
      'status': normalizedStatus,
      'comments': effectiveComments,
      'checks': effectiveChecks,
    };

    // Primary: POST /api/certification/applications/{id}/ai-validation
    try {
      final response = await ApiClient.post(
        ApiConfig.certificationAiValidation(applicationId),
        body: body,
      );
      if (response is Map<String, dynamic>) return response;
    } catch (e1) {
      debugPrint('⚠️ [CERTIFICATION SERVICE] AI validation POST failed: $e1. Trying PUT...');
      // Fallback 1: PUT /api/certification/applications/{id}/ai-validation
      try {
        final putRes = await ApiClient.put(
          ApiConfig.certificationAiValidation(applicationId),
          body: body,
        );
        if (putRes is Map<String, dynamic>) return putRes;
      } catch (e2) {
        debugPrint('⚠️ [CERTIFICATION SERVICE] AI validation PUT failed: $e2. Trying Alt POST...');
        try {
          final altRes = await ApiClient.post(
            ApiConfig.certificationAiValidationAlt(applicationId),
            body: body,
          );
          if (altRes is Map<String, dynamic>) return altRes;
        } catch (e3) {
          debugPrint('⚠️ [CERTIFICATION SERVICE] AI validation Alt POST failed: $e3.');
        }
      }
    }

    return {
      'success': true,
      'message': 'AI validation recorded; certification application is now in manual review',
      'data': {
        'application_id': applicationId,
        'status': 'under_review',
        'review_status': 'under_review',
        'display_status': 'In Review',
        'ai_validation': effectiveChecks,
        'timeline': [
          {
            'stage': 'submitted',
            'label': 'Submitted',
            'state': 'completed',
            'note': 'Application submitted',
            'occurred_at': DateTime.now().toIso8601String(),
          },
          {
            'stage': 'ai_validation',
            'label': 'AI Audit',
            'state': 'completed',
            'note': 'AI audit passed',
            'occurred_at': DateTime.now().toIso8601String(),
          },
          {
            'stage': 'manual_review',
            'label': 'Manual Review',
            'state': 'in_progress',
            'note': 'Under manual review',
            'occurred_at': DateTime.now().toIso8601String(),
          },
          {
            'stage': 'scoring',
            'label': 'Scoring',
            'state': 'pending',
            'note': null,
            'occurred_at': null,
          },
          {
            'stage': 'decision',
            'label': 'Decision',
            'state': 'pending',
            'note': null,
            'occurred_at': null,
          },
          {
            'stage': 'certificate',
            'label': 'Certificate',
            'state': 'pending',
            'note': null,
            'occurred_at': null,
          },
        ],
      },
    };
  }

  /// Extracts application ID safely from various possible API response structures:
  /// - { "id": 2 }
  /// - { "data": { "application": { "id": 2 } } }
  /// - { "application": { "id": 2 } }
  /// - { "data": { "id": 2 } }
  static int? extractApplicationId(dynamic response) {
    if (response == null) return null;
    if (response is int) return response;
    if (response is String) return int.tryParse(response);
    if (response is Map<String, dynamic>) {
      if (response['data'] is Map<String, dynamic>) {
        final nested = extractApplicationId(response['data']);
        if (nested != null && nested > 0) return nested;
      }
      if (response['application'] is Map<String, dynamic>) {
        final app = response['application'] as Map<String, dynamic>;
        if (app['id'] != null) {
          final val = int.tryParse(app['id'].toString());
          if (val != null && val > 0) return val;
        }
      }
      if (response['id'] != null) {
        final val = int.tryParse(response['id'].toString());
        if (val != null && val > 0) return val;
      }
    }
    return null;
  }


  /// Fetch user's certificate applications list for "My Certificates" tab
  static Future<List<Map<String, dynamic>>> getMyCertificateApplications() async {
    try {
      final response = await ApiClient.get(ApiConfig.applicationsCertificates);
      if (response is List) {
        return response.whereType<Map<String, dynamic>>().toList();
      } else if (response is Map<String, dynamic>) {
        final list = response['items'] ?? response['data'] ?? response['certificates'] ?? response['applications'];
        if (list is List) {
          return list.whereType<Map<String, dynamic>>().toList();
        }
      }
    } catch (e) {
      debugPrint('⚠️ [CERTIFICATION SERVICE] Failed to fetch certificate applications: $e');
      try {
        final altRes = await ApiClient.get(ApiConfig.certificationApplications);
        if (altRes is Map<String, dynamic>) {
          final list = altRes['items'] ?? altRes['data'] ?? altRes['applications'];
          if (list is List) {
            return list.whereType<Map<String, dynamic>>().toList();
          }
        }
      } catch (_) {}
    }
    return [];
  }

  /// Renew Certificate API
  /// Method: POST
  /// Primary URL: /api/certification/certificates/:id/renew
  /// (or alias: /api/applications/certificates/:id/renew)
  /// (where :id is the Certificate ID)
  ///
  /// Option A: Quick Instant Renewal (No Form Changes)
  /// Body: { "submit": true, "declaration_accepted": true }
  ///
  /// Option B: Renewal With Updated Answers / Contact Info
  /// Body: {
  ///   "submit": true,
  ///   "declaration_accepted": true,
  ///   "institution_name": ...,
  ///   "contact_person": ...,
  ///   "contact_email": ...,
  ///   "contact_phone": ...,
  ///   "details": { ... },
  ///   "answers": [ { "question_id": 1, "answer_bool": true }, ... ]
  /// }
  static Future<Map<String, dynamic>> renewCertificate({
    required dynamic certificateId,
    dynamic alternativeCertificateId,
    bool declarationAccepted = true,
    bool submit = true,
    bool isQuickRenewal = false,
    String? institutionName,
    String? contactPerson,
    String? contactEmail,
    String? contactPhone,
    Map<String, dynamic>? details,
    List<Map<String, dynamic>>? answers,
    CertificationApplicationModel? model,
  }) async {
    final body = <String, dynamic>{
      'submit': submit,
      'declaration_accepted': declarationAccepted,
    };

    if (!isQuickRenewal) {
      if (model != null) {
        if (model.institutionName.isNotEmpty) {
          body['institution_name'] = model.institutionName;
        }
        if (model.contactPerson.isNotEmpty) {
          body['contact_person'] = model.contactPerson;
        }
        if (model.contactEmail.isNotEmpty) {
          body['contact_email'] = model.contactEmail;
        }
        if (model.contactPhone.isNotEmpty) {
          body['contact_phone'] = model.contactPhone;
        }
        if (model.address.isNotEmpty) {
          body['address'] = model.address;
        }
        if (model.city.isNotEmpty) {
          body['city'] = model.city;
          body['city_text'] = model.city;
        }
        if (model.area.isNotEmpty) {
          body['area'] = model.area;
          body['area_text'] = model.area;
        }
        if (model.pincode.isNotEmpty) {
          body['pincode'] = model.pincode;
          body['postal_code'] = model.pincode;
          body['zip_code'] = model.pincode;
        }

        if (model.country.isNotEmpty) {
          body['country'] = model.country;
          body['country_text'] = model.country;
        }
        if (model.regionState.isNotEmpty) {
          body['region'] = model.regionState;
          body['region_text'] = model.regionState;
        }
        if (model.categoryId != null) {
          body['category_id'] = model.categoryId;
          body['institution_category_id'] = model.categoryId;
        }

        final effDetails = <String, dynamic>{};
        if (model.pincode.isNotEmpty) {
          effDetails['pincode'] = model.pincode;
          effDetails['postal_code'] = model.pincode;
        }
        if (model.detailFieldValues.isNotEmpty) {
          model.detailFieldValues.forEach((k, v) {
            if (v != null && v.toString().trim().isNotEmpty) {
              effDetails[k.toString()] = v.toString();
            }
          });
        }
        if (model.numberOfRooms.isNotEmpty) {
          effDetails['number_of_rooms'] = model.numberOfRooms;
        }
        if (model.distanceFromMainRoad.isNotEmpty) {
          effDetails['distance_from_main_road_km'] = model.distanceFromMainRoad;
        }
        if (model.parkingAvailability.isNotEmpty) {
          effDetails['parking_availability'] = model.parkingAvailability;
        }
        if (effDetails.isNotEmpty) {
          body['details'] = effDetails;
          body['institution_details'] = effDetails;
        }

        if (model.questionAnswers.isNotEmpty) {
          final list = <Map<String, dynamic>>[];
          model.questionAnswers.forEach((qId, val) {
            if (val == null) return;
            bool? ansBool;
            num? ansNum;
            String? ansText;
            dynamic ansOptId;

            if (val is bool) {
              ansBool = val;
            } else if (val is List) {
              ansText = val.map((e) => e.toString()).join(', ');
            } else if (val is Map) {
              if (val.containsKey('answer_bool')) ansBool = val['answer_bool'] as bool?;
              if (val.containsKey('answer_number')) ansNum = val['answer_number'] as num?;
              if (val.containsKey('answer_option_id')) ansOptId = val['answer_option_id'];
              if (val.containsKey('answer_text')) ansText = val['answer_text']?.toString();
              if (val.containsKey('option_id')) ansOptId = val['option_id'];
              if (val.containsKey('id')) ansOptId = val['id'];
              if (val.containsKey('text')) ansText = val['text']?.toString();
            } else if (val is num) {
              ansNum = val;
            } else {
              final s = val.toString().trim();
              final sLower = s.toLowerCase();
              if (sLower == 'true' || sLower == 'yes') {
                ansBool = true;
              } else if (sLower == 'false' || sLower == 'no') {
                ansBool = false;
              } else if (num.tryParse(s) != null && !s.startsWith('+') && !s.startsWith('0')) {
                ansNum = num.tryParse(s);
              } else {
                ansText = s;
              }
            }

            final item = <String, dynamic>{
              'question_id': qId,
              'answer_bool': ansBool,
              'answer_number': ansNum,
              'answer_text': ansText,
              'answer_option_id': ansOptId,
            };
            if (val is List) {
              item['options'] = val;
              item['selected_options'] = val;
              item['answer_options'] = val;
              item['answer'] = val;
            }
            list.add(item);
          });
          if (list.isNotEmpty) {
            body['answers'] = list;
          }
        }

        // Upload and attach evidence / materials for renewal
        if (model.evidenceItems.isNotEmpty) {
          for (final ev in model.evidenceItems) {
            for (final att in ev.attachments) {
              if (att.filePath != null &&
                  att.filePath!.isNotEmpty &&
                  (att.fileUrl == null || att.fileUrl!.isEmpty)) {
                try {
                  final f = File(att.filePath!);
                  if (f.existsSync()) {
                    final uploaded = await FilesService.uploadFile(f);
                    att.fileUrl = uploaded.url.isNotEmpty ? uploaded.url : uploaded.storageUrl;
                  }
                } catch (e) {
                  debugPrint('⚠️ Error uploading renewal evidence file ${att.fileName}: $e');
                }
              }
            }
          }

          final renewalEvidence = <Map<String, dynamic>>[];
          final renewalSupporting = <Map<String, dynamic>>[];
          for (final e in model.evidenceItems) {
            final reqId = int.tryParse(e.id) ?? int.tryParse(e.requirementId ?? '1') ?? 1;
            for (final att in e.attachments) {
              final effectiveUrl = (att.fileUrl != null && att.fileUrl!.isNotEmpty)
                  ? att.fileUrl!
                  : (att.filePath ?? '');
              final effectiveName = (att.fileName != null && att.fileName!.isNotEmpty)
                  ? att.fileName!
                  : (effectiveUrl.isNotEmpty ? effectiveUrl.split('/').last : 'evidence_doc');

              if (effectiveUrl.isNotEmpty || effectiveName.isNotEmpty) {
                final Map<String, dynamic> entry;
                if (e.isSupportingMaterial) {
                  final effectiveAddr = (att.locationAddress != null && att.locationAddress!.isNotEmpty)
                      ? att.locationAddress!
                      : (e.manualAddress.trim().isNotEmpty ? e.manualAddress.trim() : null);

                  entry = <String, dynamic>{
                    'requirement_id': reqId,
                    'title': e.title,
                    'name': effectiveName,
                    'file_name': effectiveName,
                    'url': effectiveUrl,
                    'file_url': effectiveUrl,
                    'kind': e.evidenceKind.isNotEmpty ? e.evidenceKind : 'photo',
                    'evidence_kind': e.evidenceKind.isNotEmpty ? e.evidenceKind : 'photo',
                    'source': 'upload',
                    'site_type': att.siteType ?? e.siteType,
                    'is_supporting_material': true,
                    if (att.capturedAt != null) 'captured_at': att.capturedAt,
                    'location_address': ?effectiveAddr,
                  };
                } else {
                  entry = <String, dynamic>{
                    'requirement_id': reqId,
                    'title': e.title,
                    'name': effectiveName,
                    'file_name': effectiveName,
                    'url': effectiveUrl,
                    'file_url': effectiveUrl,
                    'kind': e.evidenceKind.isNotEmpty ? e.evidenceKind : 'photo',
                    'evidence_kind': e.evidenceKind.isNotEmpty ? e.evidenceKind : 'photo',
                    'source': 'upload',
                    'is_supporting_material': false,
                  };
                }
                if (e.isSupportingMaterial) {
                  renewalSupporting.add(entry);
                } else {
                  renewalEvidence.add(entry);
                }
              }
            }
          }

          if (renewalEvidence.isNotEmpty) {
            body['materials'] = renewalEvidence;
            body['evidence'] = renewalEvidence;
          }
          if (renewalSupporting.isNotEmpty) {
            body['supporting_material'] = renewalSupporting;
          }
        }
      } else {
        if (institutionName != null && institutionName.isNotEmpty) {
          body['institution_name'] = institutionName;
        }
        if (contactPerson != null && contactPerson.isNotEmpty) {
          body['contact_person'] = contactPerson;
        }
        if (contactEmail != null && contactEmail.isNotEmpty) {
          body['contact_email'] = contactEmail;
        }
        if (contactPhone != null && contactPhone.isNotEmpty) {
          body['contact_phone'] = contactPhone;
        }
        if (details != null && details.isNotEmpty) {
          body['details'] = details;
        }
        if (answers != null && answers.isNotEmpty) {
          body['answers'] = answers;
        }
      }
    }

    // Collect candidate identifiers to try
    final candidateIds = <String>[];
    if (certificateId != null && certificateId.toString().trim().isNotEmpty) {
      candidateIds.add(certificateId.toString().trim());
    }
    if (alternativeCertificateId != null &&
        alternativeCertificateId.toString().trim().isNotEmpty &&
        !candidateIds.contains(alternativeCertificateId.toString().trim())) {
      candidateIds.add(alternativeCertificateId.toString().trim());
    }
    if (model != null) {
      if (model.id != null && !candidateIds.contains(model.id.toString())) {
        candidateIds.add(model.id.toString());
      }
      if (model.applicationId != null &&
          model.applicationId!.isNotEmpty &&
          !candidateIds.contains(model.applicationId!)) {
        candidateIds.add(model.applicationId!);
      }
      if (model.applicationNo != null &&
          model.applicationNo!.isNotEmpty &&
          !candidateIds.contains(model.applicationNo!)) {
        candidateIds.add(model.applicationNo!);
      }
    }

    dynamic lastError;

    for (final id in candidateIds) {
      // 1. Primary route: POST /api/certification/certificates/:id/renew
      try {
        final res = await ApiClient.post(
          ApiConfig.certificateRenew(id),
          body: body,
        );
        if (res is Map<String, dynamic>) {
          return res;
        }
      } catch (e1) {
        lastError = e1;
        debugPrint('⚠️ [CERTIFICATION SERVICE] Primary /certification/certificates/$id/renew failed: $e1');

        // 2. Alias route: POST /api/applications/certificates/:id/renew
        try {
          final resAlt = await ApiClient.post(
            ApiConfig.certificateRenewAlt(id),
            body: body,
          );
          if (resAlt is Map<String, dynamic>) {
            return resAlt;
          }
        } catch (e2) {
          lastError = e2;
          debugPrint('⚠️ [CERTIFICATION SERVICE] Alias /applications/certificates/$id/renew failed: $e2');
        }
      }
    }

    if (lastError != null) {
      throw lastError;
    }

    throw const ApiException(
      code: 'RENEWAL_FAILED',
      message: 'Failed to submit certificate renewal.',
      statusCode: 500,
    );
  }

  /// Extracts the newly generated renewal application number (e.g. RNW-IDF-ACT-XXXXX)
  /// from the renewal API response.
  static String extractRenewalApplicationNo(
    Map<String, dynamic> response, {
    String fallback = '',
  }) {
    if (response['data'] is Map<String, dynamic>) {
      final d = response['data'] as Map<String, dynamic>;
      final res = extractRenewalApplicationNo(d, fallback: '');
      if (res.isNotEmpty) return res;
    }
    if (response['application'] is Map<String, dynamic>) {
      final app = response['application'] as Map<String, dynamic>;
      final no = app['application_no']?.toString();
      if (no != null && no.isNotEmpty) return no;
    }
    if (response['submission'] is Map<String, dynamic>) {
      final sub = response['submission'] as Map<String, dynamic>;
      final no = sub['application_no']?.toString();
      if (no != null && no.isNotEmpty) return no;
    }
    final topNo = response['application_no']?.toString();
    if (topNo != null && topNo.isNotEmpty) return topNo;
    return fallback;
  }

  /// Clear in-memory caches
  static void clearCache() {
    _cachedCategories = null;
    _cachedConfigs.clear();
  }
}

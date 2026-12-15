import 'dart:io';
import 'api_client.dart';
import 'api_config.dart';
import 'token_storage.dart';

class FootstepTargetResult {
  final int? targetId;
  final double? target;

  const FootstepTargetResult({
    this.targetId,
    this.target,
  });
}

class ProgramHistoryLock {
  final int sessionsCount;
  final int totalWalkedSteps;
  final double totalDistance;
  final int totalCalories;
  final double totalActiveTime;
  final String? lastSubmittedAt;
  final String? submissionSource;
  final bool hasMobileSubmission;
  final bool hasWebSubmission;
  final bool lockedByMobile;
  final bool lockedByWeb;
  final bool canSubmitMobile;
  final bool canSubmitWeb;
  final bool isMobileDisabled;
  final bool isWebDisabled;
  final int? targetStep;
  final bool? isRegistered;

  const ProgramHistoryLock({
    this.sessionsCount = 0,
    this.totalWalkedSteps = 0,
    this.totalDistance = 0.0,
    this.totalCalories = 0,
    this.totalActiveTime = 0.0,
    this.lastSubmittedAt,
    this.submissionSource,
    this.hasMobileSubmission = false,
    this.hasWebSubmission = false,
    this.lockedByMobile = false,
    this.lockedByWeb = false,
    this.canSubmitMobile = true,
    this.canSubmitWeb = true,
    this.isMobileDisabled = false,
    this.isWebDisabled = false,
    this.targetStep,
    this.isRegistered,
  });

  factory ProgramHistoryLock.fromJson(Map<String, dynamic> json) {
    bool parseBool(dynamic v, {bool defaultVal = false}) {
      if (v == null) return defaultVal;
      if (v is bool) return v;
      if (v is num) return v != 0;
      final s = v.toString().trim().toLowerCase();
      if (s == 'true' || s == '1') return true;
      if (s == 'false' || s == '0') return false;
      return defaultVal;
    }

    int parseInt(dynamic v, {int defaultVal = 0}) {
      if (v == null) return defaultVal;
      if (v is int) return v;
      if (v is num) return v.toInt();
      return int.tryParse(v.toString()) ?? defaultVal;
    }

    double parseDouble(dynamic v, {double defaultVal = 0.0}) {
      if (v == null) return defaultVal;
      if (v is num) return v.toDouble();
      return double.tryParse(v.toString()) ?? defaultVal;
    }

    final hasWeb = parseBool(json['has_web_submission']);
    final lockedWeb = parseBool(json['locked_by_web'], defaultVal: hasWeb);
    final mobileDisabled = parseBool(json['is_mobile_disabled'], defaultVal: lockedWeb);
    final canMobile = parseBool(json['can_submit_mobile'], defaultVal: !mobileDisabled);

    return ProgramHistoryLock(
      sessionsCount: parseInt(json['sessions_count']),
      totalWalkedSteps: parseInt(json['total_walked_steps']),
      totalDistance: parseDouble(json['total_distance']),
      totalCalories: parseInt(json['total_calories']),
      totalActiveTime: parseDouble(json['total_active_time']),
      lastSubmittedAt: json['last_submitted_at']?.toString(),
      submissionSource: json['submission_source']?.toString(),
      hasMobileSubmission: parseBool(json['has_mobile_submission']),
      hasWebSubmission: hasWeb,
      lockedByMobile: parseBool(json['locked_by_mobile']),
      lockedByWeb: lockedWeb,
      canSubmitMobile: canMobile,
      canSubmitWeb: parseBool(json['can_submit_web'], defaultVal: true),
      isMobileDisabled: mobileDisabled,
      isWebDisabled: parseBool(json['is_web_disabled']),
      targetStep: json['target_step'] != null ? parseInt(json['target_step']) : null,
      isRegistered: json['is_registered'] != null ? parseBool(json['is_registered']) : null,
    );
  }
}

class ProgramFootTargetItem {
  final int id;
  final int programId;
  final String? programNo;
  final String title;
  final String programName;
  final bool footStep;
  final int? targetStep;
  final int? defaultTargetStep;
  final int? customTargetStep;
  final bool isCustomTarget;
  final String? startDate;
  final String? endDate;
  final String eventStatus;
  final bool isRegistered;
  final String? submissionSource;
  final bool hasMobileSubmission;
  final bool hasWebSubmission;
  final bool canSubmitMobile;
  final bool canSubmitWeb;
  final bool isMobileDisabled;
  final bool isWebDisabled;
  final int totalWalkedSteps;

  const ProgramFootTargetItem({
    required this.id,
    required this.programId,
    this.programNo,
    required this.title,
    required this.programName,
    this.footStep = true,
    this.targetStep,
    this.defaultTargetStep,
    this.customTargetStep,
    this.isCustomTarget = false,
    this.startDate,
    this.endDate,
    this.eventStatus = 'upcoming',
    this.isRegistered = false,
    this.submissionSource,
    this.hasMobileSubmission = false,
    this.hasWebSubmission = false,
    this.canSubmitMobile = true,
    this.canSubmitWeb = true,
    this.isMobileDisabled = false,
    this.isWebDisabled = false,
    this.totalWalkedSteps = 0,
  });

  factory ProgramFootTargetItem.fromJson(Map<String, dynamic> json) {
    bool parseBool(dynamic v, {bool defaultVal = false}) {
      if (v == null) return defaultVal;
      if (v is bool) return v;
      if (v is num) return v != 0;
      final s = v.toString().trim().toLowerCase();
      if (s == 'true' || s == '1') return true;
      if (s == 'false' || s == '0') return false;
      return defaultVal;
    }

    int parseInt(dynamic v, {int defaultVal = 0}) {
      if (v == null) return defaultVal;
      if (v is int) return v;
      if (v is num) return v.toInt();
      return int.tryParse(v.toString()) ?? defaultVal;
    }

    final idVal = parseInt(json['id'] ?? json['program_id']);
    final progIdVal = parseInt(json['program_id'] ?? json['id'], defaultVal: idVal);
    final rawTarget = json['target_step'] ?? json['custom_target_step'];
    final rawDefaultTarget = json['default_target_step'];
    final rawCustomTarget = json['custom_target_step'];

    return ProgramFootTargetItem(
      id: idVal,
      programId: progIdVal,
      programNo: json['program_no']?.toString(),
      title: (json['title'] ?? json['program_name'] ?? '').toString(),
      programName: (json['program_name'] ?? json['title'] ?? '').toString(),
      footStep: parseBool(json['foot_step'], defaultVal: true),
      targetStep: rawTarget != null ? parseInt(rawTarget) : null,
      defaultTargetStep:
          rawDefaultTarget != null ? parseInt(rawDefaultTarget) : null,
      customTargetStep:
          rawCustomTarget != null ? parseInt(rawCustomTarget) : null,
      isCustomTarget: parseBool(json['is_custom_target']),
      startDate: json['start_date']?.toString(),
      endDate: json['end_date']?.toString(),
      eventStatus: (json['event_status'] ?? 'upcoming').toString(),
      isRegistered: parseBool(json['is_registered']),
      submissionSource: json['submission_source']?.toString(),
      hasMobileSubmission: parseBool(json['has_mobile_submission']),
      hasWebSubmission: parseBool(json['has_web_submission']),
      canSubmitMobile: parseBool(json['can_submit_mobile'], defaultVal: true),
      canSubmitWeb: parseBool(json['can_submit_web'], defaultVal: true),
      isMobileDisabled: parseBool(json['is_mobile_disabled']),
      isWebDisabled: parseBool(json['is_web_disabled']),
      totalWalkedSteps: parseInt(json['total_walked_steps']),
    );
  }
}

class ProgramFootTargetUpdateResult {
  final String message;
  final ProgramFootTargetItem? item;

  const ProgramFootTargetUpdateResult({
    this.message = '',
    this.item,
  });
}

class HistoryDocumentUploadResult {
  final int? fileId;
  final int? documentFileId;
  final String url;
  final String documentUrl;
  final String storageUrl;
  final String name;
  final String documentName;
  final String mimeType;
  final int size;

  const HistoryDocumentUploadResult({
    this.fileId,
    this.documentFileId,
    required this.url,
    required this.documentUrl,
    required this.storageUrl,
    required this.name,
    required this.documentName,
    this.mimeType = '',
    this.size = 0,
  });

  factory HistoryDocumentUploadResult.fromJson(Map<String, dynamic> json) {
    final effectiveId = json['document_file_id'] is int
        ? json['document_file_id'] as int
        : (json['file_id'] is int
            ? json['file_id'] as int
            : int.tryParse('${json['document_file_id'] ?? json['file_id'] ?? json['id'] ?? ''}'));
    final docUrl = (json['document_url'] ?? json['url'] ?? json['storage_url'] ?? '').toString();
    final docName = (json['document_name'] ?? json['name'] ?? json['original_name'] ?? '').toString();

    return HistoryDocumentUploadResult(
      fileId: effectiveId,
      documentFileId: effectiveId,
      url: (json['url'] ?? docUrl).toString(),
      documentUrl: docUrl,
      storageUrl: (json['storage_url'] ?? docUrl).toString(),
      name: (json['name'] ?? docName).toString(),
      documentName: docName,
      mimeType: (json['mime_type'] ?? '').toString(),
      size: json['size'] is int
          ? json['size'] as int
          : int.tryParse('${json['size'] ?? json['size_bytes'] ?? 0}') ?? 0,
    );
  }
}

class ProgramHistorySubmitResult {
  final Map<String, dynamic>? history;
  final ProgramHistoryLock? submissionLock;

  const ProgramHistorySubmitResult({
    this.history,
    this.submissionLock,
  });
}

class ProgramHistoryResponse {
  final Map<String, dynamic>? program;
  final ProgramHistoryLock? summary;
  final ProgramHistoryLock? submissionLock;
  final List<Map<String, dynamic>> items;

  const ProgramHistoryResponse({
    this.program,
    this.summary,
    this.submissionLock,
    this.items = const [],
  });
}

class FootstepService {
  static int? _tryParseInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value.toString());
  }

  static double? _tryParseDouble(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString());
  }

  /// B. Fetch Foot Step Target Programs
  /// GET /api/programs/foot/target (fallback: GET /api/foot/target)
  static Future<List<ProgramFootTargetItem>> getFootTargetPrograms({
    String? status,
    String? search,
    bool? registeredOnly,
  }) async {
    final queryParams = <String, String>{};
    if (status != null && status.trim().isNotEmpty) {
      queryParams['status'] = status.trim();
    }
    if (search != null && search.trim().isNotEmpty) {
      queryParams['search'] = search.trim();
    }
    if (registeredOnly == true) {
      queryParams['registered_only'] = 'true';
    }

    dynamic response;
    try {
      response = await ApiClient.get(
        ApiConfig.programsFootTarget,
        queryParams: queryParams.isNotEmpty ? queryParams : null,
      );
    } on ApiException catch (e) {
      if (e.statusCode == 404) {
        response = await ApiClient.get(
          ApiConfig.footTarget,
          queryParams: queryParams.isNotEmpty ? queryParams : null,
        );
      } else {
        rethrow;
      }
    }

    if (response is Map<String, dynamic>) {
      final data = response['data'] is Map<String, dynamic>
          ? response['data'] as Map<String, dynamic>
          : response;
      final list = data['items'] is List
          ? data['items'] as List
          : (data['programs'] is List ? data['programs'] as List : []);
      return list
          .whereType<Map>()
          .map((e) => ProgramFootTargetItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    }
    return const [];
  }

  /// Update personal target steps for a program
  /// PUT / PATCH / POST /api/programs/foot/target (fallback: /api/foot/target)
  static Future<ProgramFootTargetUpdateResult> updateProgramFootTarget({
    required int programId,
    required int targetStep,
  }) async {
    final body = <String, dynamic>{
      'program_id': programId,
      'target_step': targetStep,
    };

    final attempts = <Future<dynamic> Function()>[
      () => ApiClient.put(ApiConfig.programsFootTarget, body: body),
      () => ApiClient.patch(ApiConfig.programsFootTarget, body: body),
      () => ApiClient.post(ApiConfig.programsFootTarget, body: body),
      () => ApiClient.put(ApiConfig.footTarget, body: body),
      () => ApiClient.patch(ApiConfig.footTarget, body: body),
      () => ApiClient.post(ApiConfig.footTarget, body: body),
    ];

    dynamic response;
    ApiException? lastNotFoundOrMethod;
    for (final call in attempts) {
      try {
        response = await call();
        lastNotFoundOrMethod = null;
        break;
      } on ApiException catch (e) {
        if (e.statusCode == 404 || e.statusCode == 405) {
          lastNotFoundOrMethod = e;
          continue;
        }
        rethrow;
      }
    }

    if (lastNotFoundOrMethod != null) {
      throw lastNotFoundOrMethod;
    }

    if (response is Map<String, dynamic>) {
      final msg = (response['message'] ?? '').toString().trim();
      final data = response['data'] is Map<String, dynamic>
          ? response['data'] as Map<String, dynamic>
          : response;
      return ProgramFootTargetUpdateResult(
        message: msg.isNotEmpty
            ? msg
            : 'Personal target steps updated successfully',
        item: ProgramFootTargetItem.fromJson(data),
      );
    }

    return const ProgramFootTargetUpdateResult(
      message: 'Personal target steps updated successfully',
    );
  }

  /// D. Upload Proof Document Separately
  /// POST /api/programs/history/document (fallback: POST /api/history/document)
  static Future<HistoryDocumentUploadResult> uploadHistoryDocument(File file) async {
    dynamic response;
    try {
      response = await ApiClient.multipartPost(
        ApiConfig.programsHistoryDocument,
        fileField: 'document',
        file: file,
      );
    } on ApiException catch (e) {
      if (e.statusCode == 404) {
        response = await ApiClient.multipartPost(
          ApiConfig.historyDocument,
          fileField: 'document',
          file: file,
        );
      } else {
        rethrow;
      }
    }

    if (response is Map<String, dynamic>) {
      final data = response['data'] is Map<String, dynamic>
          ? response['data'] as Map<String, dynamic>
          : response;
      return HistoryDocumentUploadResult.fromJson(data);
    }

    throw const ApiException(
      code: 'UPLOAD_FAILED',
      message: 'Failed to upload step proof document.',
      statusCode: 500,
    );
  }

  /// C. Submit Step Tracking History (POST history)
  /// Online: JSON to POST /api/programs/:id/history | /api/programs/history | /api/history
  /// Offline: multipart/form-data (when [documentFile] given without pre-upload) OR JSON with [documentFileId]/[documentUrl]
  static Future<ProgramHistorySubmitResult> submitProgramHistory({
    int? programId,
    required int walkedSteps,
    required double distance,
    required int calories,
    required double activeTime,
    required String status, // 'online' or 'offline'
    File? documentFile,
    int? documentFileId,
    String? documentUrl,
  }) async {
    final String primaryUrl = (programId != null && programId > 0)
        ? ApiConfig.programHistory(programId)
        : ApiConfig.programsHistory;
    final String fallbackUrl = ApiConfig.history;

    final String distanceStr = distance.toStringAsFixed(2);
    final String activeTimeStr = activeTime.toStringAsFixed(1);
    final double roundedDistance = double.parse(distanceStr);
    final double roundedActiveTime = double.parse(activeTimeStr);

    dynamic response;

    if (status == 'offline' &&
        documentFile != null &&
        documentFileId == null &&
        (documentUrl == null || documentUrl.isEmpty)) {
      final fields = <String, String>{
        if (programId != null && programId > 0) 'program_id': programId.toString(),
        'walkedSteps': walkedSteps.toString(),
        'distance': distanceStr,
        'calories': calories.toString(),
        'activeTime': activeTimeStr,
        'status': 'offline',
        'source': 'mobile',
      };

      try {
        response = await ApiClient.multipartPost(
          primaryUrl,
          fileField: 'document',
          file: documentFile,
          fields: fields,
        );
      } on ApiException catch (e) {
        if (e.statusCode == 404) {
          response = await ApiClient.multipartPost(
            fallbackUrl,
            fileField: 'document',
            file: documentFile,
            fields: fields,
          );
        } else {
          rethrow;
        }
      }
    } else {
      final body = <String, dynamic>{
        if (programId != null && programId > 0) 'program_id': programId,
        'walkedSteps': walkedSteps,
        'distance': roundedDistance,
        'calories': calories,
        'activeTime': roundedActiveTime,
        'status': status,
        'source': 'mobile',
        if (status == 'offline' && documentFileId != null && documentFileId > 0)
          'document_file_id': documentFileId,
        if (status == 'offline' && documentUrl != null && documentUrl.isNotEmpty)
          'document_url': documentUrl,
      };

      try {
        response = await ApiClient.post(
          primaryUrl,
          body: body,
        );
      } on ApiException catch (e) {
        if (e.statusCode == 404) {
          response = await ApiClient.post(
            fallbackUrl,
            body: body,
          );
        } else {
          rethrow;
        }
      }
    }

    if (response is Map<String, dynamic>) {
      final data = response['data'] is Map<String, dynamic>
          ? response['data'] as Map<String, dynamic>
          : response;
      final historyMap = data['history'] is Map<String, dynamic>
          ? Map<String, dynamic>.from(data['history'] as Map)
          : null;
      final lockMap = data['submission_lock'] is Map<String, dynamic>
          ? ProgramHistoryLock.fromJson(data['submission_lock'] as Map<String, dynamic>)
          : null;
      return ProgramHistorySubmitResult(
        history: historyMap,
        submissionLock: lockMap,
      );
    }

    return const ProgramHistorySubmitResult();
  }

  /// E. Fetch Step Tracking History (GET history)
  /// GET /api/programs/:id/history | GET /api/programs/history | GET /api/history
  static Future<ProgramHistoryResponse> getProgramHistory({
    dynamic programId,
    int page = 1,
    int limit = 50,
  }) async {
    final progIdStr = programId?.toString().trim() ?? '';
    final hasProgramId = progIdStr.isNotEmpty && progIdStr != '0' && progIdStr != 'null';

    final queryParams = <String, String>{
      if (!hasProgramId && progIdStr.isNotEmpty && progIdStr != '0') 'program_id': progIdStr,
      'page': page.toString(),
      'limit': limit.toString(),
    };

    final String primaryUrl = hasProgramId
        ? ApiConfig.programHistory(progIdStr)
        : ApiConfig.programsHistory;

    dynamic response;
    try {
      response = await ApiClient.get(
        primaryUrl,
        queryParams: queryParams,
      );
    } on ApiException catch (e) {
      if (e.statusCode == 404) {
        response = await ApiClient.get(
          ApiConfig.history,
          queryParams: <String, String>{
            if (hasProgramId) 'program_id': progIdStr,
            'page': page.toString(),
            'limit': limit.toString(),
          },
        );
      } else {
        rethrow;
      }
    }

    if (response is List) {
      return ProgramHistoryResponse(
        items: response
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList(),
      );
    }

    if (response is Map<String, dynamic>) {
      final data = response['data'] is Map<String, dynamic>
          ? response['data'] as Map<String, dynamic>
          : response;

      final progMap = data['program'] is Map<String, dynamic>
          ? Map<String, dynamic>.from(data['program'] as Map)
          : null;
      final summaryObj = data['summary'] is Map<String, dynamic>
          ? ProgramHistoryLock.fromJson(data['summary'] as Map<String, dynamic>)
          : null;
      final lockObj = data['submission_lock'] is Map<String, dynamic>
          ? ProgramHistoryLock.fromJson(data['submission_lock'] as Map<String, dynamic>)
          : null;

      final dynamic rawList = data['items'] ??
          data['history'] ??
          data['logs'] ??
          data['result'] ??
          data['data'];

      final items = rawList is List
          ? rawList
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
          : <Map<String, dynamic>>[];

      return ProgramHistoryResponse(
        program: progMap,
        summary: summaryObj,
        submissionLock: lockObj,
        items: items,
      );
    }

    return const ProgramHistoryResponse();
  }

  /// Legacy / convenience wrapper for step history list
  static Future<List<Map<String, dynamic>>> getFootstepsHistory({
    dynamic programId,
  }) async {
    final res = await getProgramHistory(programId: programId);
    return res.items;
  }

  /// Legacy target endpoint compatibility: POST /api/v1/footstep/target
  static Future<FootstepTargetResult> saveFootstepTarget(
    int targetSteps, {
    int? programId,
  }) async {
    final userId = TokenStorage.currentUser?.id;
    final body = <String, dynamic>{
      if (userId != null && userId > 0) 'id': userId,
      if (programId != null && programId > 0) 'program_id': programId,
      'target': targetSteps.toString(),
    };

    final response = await ApiClient.post(
      ApiConfig.footstepTarget,
      body: body,
    );

    if (response is Map<String, dynamic>) {
      final resultMap = response['result'] is Map<String, dynamic>
          ? response['result'] as Map<String, dynamic>
          : (response['data'] is Map<String, dynamic>
              ? response['data'] as Map<String, dynamic>
              : response);

      final parsedId = _tryParseInt(
        resultMap['id'] ?? resultMap['targetId'] ?? resultMap['target_id'],
      );
      final parsedTarget = _tryParseDouble(resultMap['target']);
      return FootstepTargetResult(targetId: parsedId, target: parsedTarget);
    }

    return const FootstepTargetResult();
  }

  /// Legacy target endpoint compatibility: GET /api/v1/footstep/target
  static Future<FootstepTargetResult> getLatestFootstepTarget() async {
    final userId = TokenStorage.currentUser?.id;
    final queryParams = (userId != null && userId > 0) ? {'id': userId} : null;

    dynamic response;
    try {
      response = await ApiClient.get(
        ApiConfig.footstepTarget,
        queryParams: queryParams,
      );
    } catch (e) {
      if (queryParams != null) {
        response = await ApiClient.get(ApiConfig.footstepTarget);
      } else {
        rethrow;
      }
    }

    if (response is Map<String, dynamic>) {
      final resultMap = response['result'] is Map<String, dynamic>
          ? response['result'] as Map<String, dynamic>
          : (response['data'] is Map<String, dynamic>
              ? response['data'] as Map<String, dynamic>
              : response);

      final parsedId = _tryParseInt(
        resultMap['targetId'] ?? resultMap['target_id'] ?? resultMap['id'],
      );
      final parsedTarget = _tryParseDouble(resultMap['target']);
      return FootstepTargetResult(targetId: parsedId, target: parsedTarget);
    }

    return const FootstepTargetResult();
  }

  /// Delegates to submitProgramHistory for unified POST history endpoint
  static Future<ProgramHistorySubmitResult> saveFootstepsData({
    int? targetId,
    required int walkedSteps,
    required double distance,
    required int calories,
    required double activeTime,
    String? mode,
    String status = 'online',
    int? programId,
    File? documentFile,
    int? fileId,
    String? documentUrl,
  }) async {
    return submitProgramHistory(
      programId: programId,
      walkedSteps: walkedSteps,
      distance: distance,
      calories: calories,
      activeTime: activeTime,
      status: status,
      documentFile: documentFile,
      documentFileId: fileId,
      documentUrl: documentUrl,
    );
  }
}

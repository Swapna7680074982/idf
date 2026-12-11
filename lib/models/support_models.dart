class SupportIssueType {
  final int id;
  final String name;

  const SupportIssueType({
    required this.id,
    required this.name,
  });

  factory SupportIssueType.fromJson(Map<String, dynamic> json) {
    return SupportIssueType(
      id: json['id'] is int ? json['id'] as int : int.tryParse(json['id']?.toString() ?? '0') ?? 0,
      name: json['name']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
  };
}

class SupportTicket {
  final int id;
  final String ticketNo;
  final String status;
  final String? message;
  final String? createdAt;

  const SupportTicket({
    required this.id,
    required this.ticketNo,
    required this.status,
    this.message,
    this.createdAt,
  });

  factory SupportTicket.fromJson(Map<String, dynamic> json) {
    return SupportTicket(
      id: json['id'] is int ? json['id'] as int : int.tryParse(json['id']?.toString() ?? '0') ?? 0,
      ticketNo: json['ticket_no']?.toString() ?? json['ticketNo']?.toString() ?? '',
      status: json['status']?.toString() ?? 'open',
      message: json['message']?.toString(),
      createdAt: json['created_at']?.toString(),
    );
  }
}

class SupportContactInfo {
  final String email;
  final String contactEmail;
  final String prompt;
  final String title;
  final String mailto;
  final String source;
  final String updatedAt;

  const SupportContactInfo({
    this.email = 'idfactivate@gmail.com',
    this.contactEmail = 'idfactivate@gmail.com',
    this.prompt = 'Email us your questions',
    this.title = 'Contact Us',
    this.mailto = 'mailto:idfactivate@gmail.com',
    this.source = '',
    this.updatedAt = '',
  });

  String get effectiveEmail {
    if (contactEmail.trim().isNotEmpty) return contactEmail.trim();
    if (email.trim().isNotEmpty) return email.trim();
    return 'idfactivate@gmail.com';
  }

  String get effectivePrompt =>
      prompt.trim().isNotEmpty ? prompt.trim() : 'Email us your questions';

  String get effectiveTitle =>
      title.trim().isNotEmpty ? title.trim() : 'Contact Us';

  String get effectiveMailto {
    if (mailto.trim().isNotEmpty) return mailto.trim();
    return 'mailto:$effectiveEmail';
  }

  factory SupportContactInfo.fromJson(Map<String, dynamic> json) {
    final data = json['data'] is Map<String, dynamic>
        ? json['data'] as Map<String, dynamic>
        : json;
    final parsedEmail = data['email']?.toString().trim() ?? '';
    final parsedContactEmail = data['contact_email']?.toString().trim() ?? '';
    final resolvedEmail = parsedContactEmail.isNotEmpty
        ? parsedContactEmail
        : (parsedEmail.isNotEmpty ? parsedEmail : 'idfactivate@gmail.com');
    final parsedMailto = data['mailto']?.toString().trim() ?? '';

    return SupportContactInfo(
      email: parsedEmail.isNotEmpty ? parsedEmail : resolvedEmail,
      contactEmail: resolvedEmail,
      prompt: data['prompt']?.toString().trim().isNotEmpty == true
          ? data['prompt'].toString().trim()
          : 'Email us your questions',
      title: data['title']?.toString().trim().isNotEmpty == true
          ? data['title'].toString().trim()
          : 'Contact Us',
      mailto:
          parsedMailto.isNotEmpty ? parsedMailto : 'mailto:$resolvedEmail',
      source: data['source']?.toString() ?? '',
      updatedAt: data['updated_at']?.toString() ?? '',
    );
  }
}

class CreateTicketResult {
  final SupportTicket ticket;
  final String message;

  const CreateTicketResult({
    required this.ticket,
    required this.message,
  });

  factory CreateTicketResult.fromJson(Map<String, dynamic> json) {
    final msg = json['message']?.toString() ?? 'Your message has been sent.';
    final data = json['data'] is Map<String, dynamic> ? json['data'] as Map<String, dynamic> : json;
    final ticketJson = data['ticket'] is Map<String, dynamic>
        ? data['ticket'] as Map<String, dynamic>
        : data;

    return CreateTicketResult(
      ticket: SupportTicket.fromJson(ticketJson),
      message: msg,
    );
  }
}

import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/ai/job_match_models.dart';

class JobMatchMessage {
  const JobMatchMessage(this.text, {this.isUser = false});
  final String text;
  final bool isUser;
  Map<String, dynamic> toJson() => {'text': text, 'isUser': isUser};
}

/// Only conversation text and the validated assessment are stored locally.
/// CV snapshots, pending edits and undo data are deliberately not duplicated.
class JobMatchConversation {
  const JobMatchConversation({
    required this.id,
    required this.updatedAt,
    this.documentId,
    this.jobTitle = '',
    this.company = '',
    this.jobDescription = '',
    this.assessment,
    this.analysisFingerprint,
    this.messages = const [],
    this.dismissedSuggestions = const [],
  });
  final String id, updatedAt, jobTitle, company, jobDescription;
  final String? documentId, analysisFingerprint;
  final JobMatchAssessment? assessment;
  final List<JobMatchMessage> messages;
  final List<int> dismissedSuggestions;

  String get title => jobTitle.trim().isNotEmpty
      ? jobTitle.trim()
      : messages.where((message) => message.isUser).firstOrNull?.text ??
            (jobDescription.trim().isNotEmpty
                ? jobDescription.trim().split('\n').first
                : 'New chat');

  Map<String, dynamic> toJson() => {
    'id': id,
    'updatedAt': updatedAt,
    'documentId': documentId,
    'jobTitle': jobTitle,
    'company': company,
    'jobDescription': jobDescription,
    'assessment': assessment?.toJson(),
    'analysisFingerprint': analysisFingerprint,
    'messages': messages.map((message) => message.toJson()).toList(),
    'dismissedSuggestions': dismissedSuggestions,
  };

  factory JobMatchConversation.fromJson(Map<String, dynamic> json) {
    final messages = (json['messages'] as List? ?? [])
        .map(
          (item) => JobMatchMessage(
            item['text'] as String,
            isUser: item['isUser'] == true,
          ),
        )
        .toList();
    final job = json['jobDescription'] as String? ?? '';
    if (messages.length > 24 ||
        messages.any((message) => message.text.length > 6000) ||
        job.length > 12000) {
      throw const FormatException('Conversation too long');
    }
    final id = json['id'] as String;
    final updatedAt = json['updatedAt'] as String;
    if (id.isEmpty || DateTime.tryParse(updatedAt) == null) {
      throw const FormatException('Invalid conversation');
    }
    return JobMatchConversation(
      id: id,
      updatedAt: updatedAt,
      documentId: json['documentId'] as String?,
      jobTitle: json['jobTitle'] as String? ?? '',
      company: json['company'] as String? ?? '',
      jobDescription: job,
      analysisFingerprint: json['analysisFingerprint'] as String?,
      assessment: json['assessment'] is Map
          ? JobMatchAssessment.fromStoredJson(
              Map<String, dynamic>.from(json['assessment'] as Map),
            )
          : null,
      messages: messages,
      dismissedSuggestions: (json['dismissedSuggestions'] as List? ?? [])
          .whereType<int>()
          .where((i) => i >= 0 && i < 4)
          .toList(),
    );
  }
}

final jobMatchHistoryStoreProvider = Provider<JobMatchHistoryStore>(
  (_) => JobMatchHistoryStore(),
);

class JobMatchHistoryStore {
  String _key(String owner) =>
      'job_match.conversations.v1.${base64Url.encode(utf8.encode(owner))}';

  Future<List<JobMatchConversation>> load(String owner) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(owner));
    if (raw == null) return [];
    final decoded = jsonDecode(raw);
    if (decoded is! List) throw const FormatException('Invalid history');
    final conversations = <JobMatchConversation>[];
    for (final item in decoded.take(16)) {
      try {
        conversations.add(
          JobMatchConversation.fromJson(Map<String, dynamic>.from(item as Map)),
        );
      } catch (_) {
        // Preserve other conversations if a single saved entry is damaged.
      }
    }
    return conversations;
  }

  Future<void> save(
    String owner,
    List<JobMatchConversation> conversations,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final saved = await prefs.setString(
      _key(owner),
      jsonEncode(
        conversations
            .take(16)
            .map((conversation) => conversation.toJson())
            .toList(),
      ),
    );
    if (!saved) throw StateError('Could not save conversation history');
  }
}

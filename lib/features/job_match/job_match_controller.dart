import 'dart:convert';
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../app/session.dart';
import '../../core/ai/cv_ai_models.dart';
import '../../core/ai/cv_ai_prompts.dart';
import '../../core/ai/job_match_models.dart';
import '../../core/ai/cv_ai_service.dart';
import '../../core/domain/document_entity.dart';
import '../../core/domain/profile_models.dart';
import 'job_match_persistence.dart';
import 'job_match_history.dart';
import '../../core/utils/utils.dart';
export 'job_match_history.dart' show JobMatchMessage, JobMatchConversation;

class JobMatchUndo {
  const JobMatchUndo({
    required this.before,
    required this.saved,
    required this.after,
  });
  final CvDocument before, saved;
  final UserProfile after;
}

class JobMatchState {
  const JobMatchState({
    this.owner,
    this.conversationId,
    this.conversations = const [],
    this.historyLoading = false,
    this.jobTitle = '',
    this.company = '',
    this.dismissedSuggestions = const [],
    this.documentId,
    this.jobDescription = '',
    this.assessment,
    this.analysisFingerprint,
    this.proposal,
    this.proposalDocument,
    this.proposalProfile,
    this.messages = const [],
    this.undo,
    this.busy = false,
    this.error,
  });
  final String? owner, documentId, analysisFingerprint, error;
  final String jobDescription, jobTitle, company;
  final String? conversationId;
  final List<JobMatchConversation> conversations;
  final List<int> dismissedSuggestions;
  final bool historyLoading;
  final JobMatchAssessment? assessment;
  final CvAiProposal? proposal;
  final CvDocument? proposalDocument;
  final UserProfile? proposalProfile;
  final List<JobMatchMessage> messages;
  final JobMatchUndo? undo;
  final bool busy;

  JobMatchState copyWith({
    String? documentId,
    bool clearDocument = false,
    String? conversationId,
    List<JobMatchConversation>? conversations,
    bool? historyLoading,
    String? jobTitle,
    String? company,
    List<int>? dismissedSuggestions,
    String? jobDescription,
    JobMatchAssessment? Function()? assessment,
    String? analysisFingerprint,
    CvAiProposal? Function()? proposal,
    CvDocument? proposalDocument,
    UserProfile? proposalProfile,
    List<JobMatchMessage>? messages,
    JobMatchUndo? Function()? undo,
    bool? busy,
    String? Function()? error,
  }) => JobMatchState(
    owner: owner,
    conversationId: conversationId ?? this.conversationId,
    conversations: conversations ?? this.conversations,
    historyLoading: historyLoading ?? this.historyLoading,
    jobTitle: jobTitle ?? this.jobTitle,
    company: company ?? this.company,
    dismissedSuggestions: dismissedSuggestions ?? this.dismissedSuggestions,
    documentId: clearDocument ? null : documentId ?? this.documentId,
    jobDescription: jobDescription ?? this.jobDescription,
    assessment: assessment == null ? this.assessment : assessment(),
    analysisFingerprint: analysisFingerprint ?? this.analysisFingerprint,
    proposal: proposal == null ? this.proposal : proposal(),
    proposalDocument: proposalDocument ?? this.proposalDocument,
    proposalProfile: proposalProfile ?? this.proposalProfile,
    messages: messages ?? this.messages,
    undo: undo == null ? this.undo : undo(),
    busy: busy ?? this.busy,
    error: error == null ? this.error : error(),
  );
}

final jobMatchProvider = NotifierProvider<JobMatchController, JobMatchState>(
  JobMatchController.new,
);

/// Operation tokens prevent late replies from crossing accounts or CVs.
class JobMatchController extends Notifier<JobMatchState> {
  int _token = 0;
  int? _ownedToken;
  CvAiService? _ownedAi;
  Timer? _historyTimer;
  void Function()? _flushHistoryWrite;
  Future<void> _historyWrites = Future.value();
  bool get ownsInference => _ownedAi != null;

  Future<void> flushHistory() {
    _historyTimer?.cancel();
    _flushHistoryWrite?.call();
    return _historyWrites;
  }

  void cancelForOwner(String? owner) {
    if (!ref.mounted) return;
    if (state.owner == owner && ownsInference) cancel();
  }

  @override
  JobMatchState build() {
    final owner = ref.watch(
      sessionProvider2.select((value) => value.value?.id),
    );
    final token = ++_token;
    if (owner != null) {
      final store = ref.read(jobMatchHistoryStoreProvider);
      Future<void>.microtask(() async {
        try {
          final conversations = await store.load(owner);
          if (_active(owner, token)) {
            final latest = conversations.firstOrNull;
            state = latest == null
                ? state.copyWith(historyLoading: false)
                : _fromConversation(latest, conversations);
          }
        } catch (_) {
          if (_active(owner, token)) {
            state = state.copyWith(
              historyLoading: false,
              error: () => 'history_load_failed',
            );
          }
        }
      });
    }
    ref.onDispose(() {
      _historyTimer?.cancel();
      _flushHistoryWrite?.call();
      _flushHistoryWrite = null;
      _token++;
      _ownedAi?.cancel();
      _ownedAi = null;
      _ownedToken = null;
    });
    return JobMatchState(
      owner: owner,
      conversationId: newId(),
      historyLoading: owner != null,
    );
  }

  bool _active(String? owner, int token) =>
      ref.mounted &&
      _token == token &&
      owner != null &&
      ref.read(sessionProvider2).value?.id == owner;

  JobMatchState _fromConversation(
    JobMatchConversation conversation,
    List<JobMatchConversation> conversations,
  ) => JobMatchState(
    owner: state.owner,
    conversationId: conversation.id,
    conversations: conversations,
    documentId: conversation.documentId,
    jobTitle: conversation.jobTitle,
    company: conversation.company,
    jobDescription: conversation.jobDescription,
    assessment: conversation.assessment,
    analysisFingerprint: conversation.analysisFingerprint,
    messages: conversation.messages,
    dismissedSuggestions: conversation.dismissedSuggestions,
  );

  void _remember({bool immediate = false}) {
    if (!ref.mounted || state.owner == null || state.historyLoading) return;
    final current = JobMatchConversation(
      id: state.conversationId!,
      documentId: state.documentId,
      updatedAt: DateTime.now().toUtc().toIso8601String(),
      jobTitle: state.jobTitle,
      company: state.company,
      jobDescription: state.jobDescription,
      assessment: state.assessment,
      analysisFingerprint: state.analysisFingerprint,
      messages: state.messages,
      dismissedSuggestions: state.dismissedSuggestions,
    );
    final conversations = [
      current,
      ...state.conversations.where((item) => item.id != current.id),
    ].take(16).toList();
    state = state.copyWith(conversations: conversations);
    _persist(conversations, immediate: immediate);
  }

  void _persist(
    List<JobMatchConversation> conversations, {
    bool immediate = false,
  }) {
    final owner = state.owner;
    if (owner == null) return;
    final store = ref.read(jobMatchHistoryStoreProvider);
    _historyTimer?.cancel();
    void write() {
      _flushHistoryWrite = null;
      _historyWrites = _historyWrites
          .catchError((Object _) {})
          .then((_) => store.save(owner, conversations));
      unawaited(
        _historyWrites.catchError((Object _) {
          if (ref.mounted && state.owner == owner) {
            state = state.copyWith(error: () => 'history_save_failed');
          }
        }),
      );
    }

    _flushHistoryWrite = write;
    if (immediate) {
      write();
    } else {
      _historyTimer = Timer(const Duration(milliseconds: 350), write);
    }
  }

  void newChat() {
    if (state.busy || state.historyLoading) return;
    _remember(immediate: true);
    state = JobMatchState(
      owner: state.owner,
      conversationId: newId(),
      conversations: state.conversations,
      documentId: state.documentId,
    );
  }

  void openConversation(String id) {
    if (state.busy || state.historyLoading || state.conversationId == id) {
      return;
    }
    final target = state.conversations
        .where((item) => item.id == id)
        .firstOrNull;
    if (target == null) return;
    _remember(immediate: true);
    state = _fromConversation(target, state.conversations);
  }

  void deleteConversation(String id) {
    if (state.busy || state.historyLoading) return;
    _historyTimer?.cancel();
    final conversations = state.conversations
        .where((item) => item.id != id)
        .toList();
    if (state.conversationId == id) {
      state = conversations.isEmpty
          ? JobMatchState(owner: state.owner, conversationId: newId())
          : _fromConversation(conversations.first, conversations);
    } else {
      state = state.copyWith(conversations: conversations);
    }
    _persist(conversations, immediate: true);
  }

  void setJobMetadata({String? jobTitle, String? company}) {
    if (state.busy || state.historyLoading) return;
    state = state.copyWith(jobTitle: jobTitle, company: company);
    _remember();
  }

  void dismissSuggestion(int index) {
    state = state.copyWith(
      dismissedSuggestions: {...state.dismissedSuggestions, index}.toList(),
    );
    _remember();
  }

  void clearSelection() {
    if (state.busy || state.historyLoading) return;
    state = state.copyWith(
      clearDocument: true,
      messages: const [],
      error: () => null,
      assessment: () => null,
      proposal: () => null,
      undo: () => null,
    );
    _remember();
  }

  void select(String documentId) {
    if (state.historyLoading || state.busy && !ownsInference) return;
    if (state.documentId == documentId) return;
    cancel();
    state = JobMatchState(
      owner: state.owner,
      conversationId: state.conversationId,
      conversations: state.conversations,
      documentId: documentId,
      jobTitle: state.jobTitle,
      company: state.company,
      jobDescription: state.jobDescription,
    );
    _remember();
  }

  void setJobDescription(String value) {
    if (value == state.jobDescription || state.busy || state.historyLoading) {
      return;
    }
    state = state.copyWith(
      jobDescription: value,
      assessment: () => null,
      proposal: () => null,
      messages: const [],
      error: () => null,
    );
    _remember();
  }

  void dismissProposal() => state = state.copyWith(proposal: () => null);

  void cancel() {
    _token++;
    _ownedAi?.cancel();
    _ownedAi = null;
    _ownedToken = null;
    if (ref.mounted) state = state.copyWith(busy: false);
  }

  Future<void> _run(
    Future<void> Function(int token, String owner) action, {
    bool usesEngine = false,
  }) async {
    if (state.busy || state.historyLoading || state.owner == null) return;
    final owner = state.owner!;
    final token = ++_token;
    if (usesEngine) {
      final ai = ref.read(cvAiProvider);
      if (ai.busy) {
        state = state.copyWith(error: () => 'not_ready');
        return;
      }
      _ownedAi = ai;
      _ownedToken = token;
    }
    state = state.copyWith(busy: true, error: () => null);
    try {
      await action(token, owner);
    } on CvAiFailure catch (failure) {
      if (_active(owner, token)) {
        state = state.copyWith(error: () => failure.code);
      }
    } catch (_) {
      if (_active(owner, token)) {
        state = state.copyWith(error: () => 'operation_failed');
      }
    } finally {
      if (_ownedToken == token) {
        _ownedToken = null;
        _ownedAi = null;
      }
      if (_active(owner, token)) {
        state = state.copyWith(busy: false);
        _remember(immediate: true);
      }
    }
  }

  Future<void> analyze(
    CvDocument document,
    UserProfile profile, {
    required String language,
  }) => _run((token, owner) async {
    if (document.ownerId != owner || document.id != state.documentId) {
      throw const CvAiFailure('cv_unavailable');
    }
    final job = state.jobDescription;
    final assessment = await ref
        .read(cvAiProvider)
        .analyzeJob(document, profile, job, language: language);
    if (_active(owner, token)) {
      state = state.copyWith(
        assessment: () => assessment,
        proposal: () => null,
        analysisFingerprint: jobMatchAnalysisFingerprint(document, profile),
        dismissedSuggestions: const [],
      );
    }
  }, usesEngine: true);

  Future<void> guide(
    String request, {
    required String language,
    CvDocument? document,
    UserProfile? profile,
  }) => _run((token, owner) async {
    if (document?.id != state.documentId ||
        document != null && (document.ownerId != owner || profile == null)) {
      throw const CvAiFailure('cv_unavailable');
    }
    final discussion = state.messages.reversed
        .take(4)
        .toList()
        .reversed
        .map((m) => '${m.isUser ? 'User' : 'Assistant'}: ${m.text}')
        .join('\n');
    state = state.copyWith(
      proposal: () => null,
      messages: _messagesWith(JobMatchMessage(request, isUser: true)),
    );
    final reply = await ref
        .read(cvAiProvider)
        .guide(
          request,
          language: language,
          document: document,
          profile: document == null ? null : profile,
          discussion: discussion.length > 2600
              ? discussion.substring(discussion.length - 2600)
              : discussion,
        );
    if (_active(owner, token)) {
      state = state.copyWith(messages: _messagesWith(JobMatchMessage(reply)));
    }
  }, usesEngine: true);

  Future<void> send(CvDocument document, UserProfile profile, String request) =>
      _run((token, owner) async {
        if (document.ownerId != owner || document.id != state.documentId) {
          throw const CvAiFailure('cv_unavailable');
        }
        if (request.trim().isEmpty || request.length > 2000) {
          throw const CvAiFailure('request_size');
        }
        final discussion = [
          if (state.assessment != null) state.assessment!.summary,
          if (state.assessment != null) ...state.assessment!.suggestions,
          for (final message in state.messages.skip(
            (state.messages.length - 4).clamp(0, 10000),
          ))
            '${message.isUser ? 'User' : 'Assistant'}: ${message.text}',
        ].join('\n');
        state = state.copyWith(
          proposal: () => null,
          messages: _messagesWith(JobMatchMessage(request, isUser: true)),
        );
        final proposal = await ref
            .read(cvAiProvider)
            .suggest(
              profile,
              cvAiRequestScope(request),
              request,
              jobDescription: state.jobDescription,
              conversationContext: discussion.length > 2600
                  ? discussion.substring(discussion.length - 2600)
                  : discussion,
            );
        if (proposal.changes.any((change) => change.action == 'remove') &&
                !cvAiAllowsRemoval(request) ||
            proposal.changes.any((change) => change.action == 'add') &&
                !cvAiAllowsAdditions(request)) {
          throw const CvAiFailure('invalid_proposal');
        }
        if (_active(owner, token)) {
          state = state.copyWith(
            proposal: () => proposal.changes.isEmpty ? null : proposal,
            proposalDocument: document,
            proposalProfile: profile,
            messages: _messagesWith(JobMatchMessage(proposal.reply)),
          );
        }
      }, usesEngine: true);

  List<JobMatchMessage> _messagesWith(JobMatchMessage next) =>
      List.unmodifiable([
        ...state.messages.skip((state.messages.length - 23).clamp(0, 10000)),
        next,
      ]);

  Future<void> apply() => _run((token, owner) async {
    final proposal = state.proposal;
    final document = state.proposalDocument;
    final before = state.proposalProfile;
    if (proposal == null || document == null || before == null) return;
    final after = proposal.apply(before, const CvAiScope('all'));
    final saved = await saveJobMatchProfile(
      backend: ref.read(backendProvider),
      expected: document,
      before: before,
      after: after,
      isActive: () => _active(owner, token),
    );
    if (!_active(owner, token)) return;
    ref.invalidate(documentsProvider(owner));
    state = state.copyWith(
      proposal: () => null,
      assessment: () => null,
      undo: () => JobMatchUndo(
        before: document.copyWith(profileSnapshot: before),
        saved: saved,
        after: after,
      ),
    );
  });

  Future<void> undo() => _run((token, owner) async {
    final undo = state.undo;
    if (undo == null || undo.saved.id != state.documentId) return;
    await saveJobMatchProfile(
      backend: ref.read(backendProvider),
      expected: undo.saved,
      before: undo.after,
      after: undo.before.profileSnapshot!,
      includedOverride: () => undo.before.includedProjectIds,
      sectionsOverride: (current) =>
          jsonEncode(
                current.design.sections
                    .map((section) => section.toJson())
                    .toList(),
              ) ==
              jsonEncode(
                undo.saved.design.sections
                    .map((section) => section.toJson())
                    .toList(),
              )
          ? undo.before.design.sections
          : null,
      isActive: () => _active(owner, token),
    );
    if (!_active(owner, token)) return;
    ref.invalidate(documentsProvider(owner));
    state = state.copyWith(
      undo: () => null,
      assessment: () => null,
      proposal: () => null,
    );
  });
}

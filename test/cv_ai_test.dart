import 'package:cv_portfolio_maker/core/ai/cv_ai_models.dart';
import 'package:cv_portfolio_maker/core/ai/local_cv_ai.dart';
import 'package:cv_portfolio_maker/core/domain/profile_models.dart';
import 'package:cv_portfolio_maker/features/cv_builder/cv_ai_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const profile = UserProfile(
  id: 'owner',
  details: ProfileDetails(
    fullName: 'Ada',
    summary: 'I build apps.',
    phone: '+201234567890',
  ),
  projects: [
    ProjectEntry(
      id: 'app',
      title: 'App',
      description: 'Original',
      media: ['local-image'],
      sourceUrl: 'https://example.org/repo',
      dateRange: DateRange(startIso: '2025-01-01', endIso: '2025-12-01'),
    ),
  ],
  customSections: [
    CustomSection(
      id: 'courses',
      title: 'Courses',
      entries: [CustomEntry(id: 'one', title: 'Dart')],
    ),
  ],
);

CvAiProposal proposal(List<Map<String, dynamic>> changes) =>
    CvAiProposal.fromJson({'reply': 'Suggested changes', 'changes': changes});

class _Ai extends LocalCvAi {
  @override
  bool get ready => true;
  @override
  Future<CvAiProposal> suggest(
    UserProfile profile,
    CvAiScope scope,
    String request, {
    String? jobDescription,
    String? conversationContext,
  }) async => proposal([
    {
      'action': 'update',
      'section': 'details',
      'id': '',
      'data': {'summary': 'Develops mobile applications.'},
    },
  ]);
}

void main() {
  test(
    'partial edits preserve IDs, dates, links, media and unrelated entries',
    () {
      final p = proposal([
        {
          'action': 'update',
          'section': 'projects',
          'id': 'app',
          'data': {
            'description': 'Improved',
            'dateRange': {'isCurrent': true},
          },
        },
      ]);
      final updated = p.apply(profile, const CvAiScope('projects'));
      expect(updated.projects.single.description, 'Improved');
      expect(updated.projects.single.media, ['local-image']);
      expect(updated.projects.single.sourceUrl, 'https://example.org/repo');
      expect(updated.projects.single.dateRange.startIso, '2025-01-01');
      expect(updated.projects.single.dateRange.endIso, '2025-12-01');
      expect(updated.customSections.single.entries.single.id, 'one');
      expect(profile.projects.single.description, 'Original');
    },
  );
  test(
    'atomic scope checks reject unrelated, missing and malformed changes',
    () {
      for (final changes in [
        [
          {
            'action': 'remove',
            'section': 'projects',
            'id': 'app',
            'data': <String, dynamic>{},
          },
        ],
        [
          {
            'action': 'update',
            'section': 'details',
            'id': '',
            'data': {'summary': 'Temporary'},
          },
          {
            'action': 'update',
            'section': 'projects',
            'id': 'missing',
            'data': {'title': 'Missing'},
          },
        ],
      ]) {
        expect(
          () => proposal(changes).apply(profile, const CvAiScope('details')),
          throwsA(isA<CvAiFailure>()),
        );
        expect(profile.details.summary, 'I build apps.');
        expect(profile.projects.single.id, 'app');
      }
      for (final data in [
        {
          'media': ['replaced'],
        },
        {'id': 'other'},
        {'title': <String>[]},
        {
          'dateRange': {'startIso': '2025-02-31'},
        },
        {'sourceUrl': 'javascript:alert(1)'},
      ]) {
        expect(
          () => proposal([
            {
              'action': 'update',
              'section': 'projects',
              'id': 'app',
              'data': data,
            },
          ]),
          throwsA(isA<CvAiFailure>()),
        );
      }
    },
  );
  test(
    'add/remove and custom entry scope preserve existing section boundaries',
    () {
      final p = proposal([
        {
          'action': 'add',
          'section': 'custom_entries',
          'parentId': 'courses',
          'id': '',
          'data': {'title': 'Flutter', 'content': 'State management'},
        },
        {
          'action': 'remove',
          'section': 'custom_entries',
          'parentId': 'courses',
          'id': 'one',
          'data': <String, dynamic>{},
        },
      ]);
      final updated = p.apply(
        profile,
        const CvAiScope('custom_entries', parentId: 'courses'),
      );
      expect(updated.customSections.single.id, 'courses');
      expect(updated.customSections.single.entries.single.title, 'Flutter');
      expect(updated.customSections.single.entries.single.id, isNotEmpty);
      expect(
        () => p.apply(
          profile,
          const CvAiScope('custom_entries', parentId: 'other'),
        ),
        throwsA(isA<CvAiFailure>()),
      );
    },
  );
  test(
    'prompt contains current section only and omits contact destinations',
    () {
      final prompt = cvAiPrompt(
        profile,
        const CvAiScope('details'),
        'Improve my summary',
      );
      expect(prompt, contains('I build apps.'));
      expect(prompt, isNot(contains('+201234567890')));
      expect(prompt, isNot(contains('https://example.org/repo')));
      expect(prompt, contains('Never invent'));
    },
  );
  testWidgets('suggestions are reviewed before apply and can be undone', (
    tester,
  ) async {
    UserProfile current = profile;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [localCvAiProvider.overrideWithValue(_Ai())],
        child: MaterialApp(
          home: Scaffold(
            body: CvAiDialog(
              profile: profile,
              scope: const CvAiScope('details'),
              onApply: (value) => current = value,
            ),
          ),
        ),
      ),
    );
    await tester.enterText(
      find.byKey(const Key('cv-ai-request')),
      'Improve my summary',
    );
    await tester.tap(find.text('Suggest changes'));
    await tester.pumpAndSettle();
    expect(current.details.summary, 'I build apps.');
    expect(find.text('Develops mobile applications.'), findsOneWidget);
    await tester.ensureVisible(find.text('Apply changes'));
    await tester.tap(find.text('Apply changes'));
    await tester.pumpAndSettle();
    expect(current.details.summary, 'Develops mobile applications.');
    await tester.ensureVisible(find.text('Undo last AI edit'));
    await tester.tap(find.text('Undo last AI edit'));
    await tester.pumpAndSettle();
    expect(current.details.summary, 'I build apps.');
  });
}

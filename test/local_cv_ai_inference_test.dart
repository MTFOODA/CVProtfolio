import 'dart:convert';
import 'dart:io';

import 'package:cv_portfolio_maker/core/ai/cv_ai_models.dart';
import 'package:cv_portfolio_maker/core/ai/local_cv_ai.dart';
import 'package:cv_portfolio_maker/core/domain/profile_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:llamadart/llamadart.dart';

/// Optional real inference smoke test. Supply a local GGUF with CV_AI_MODEL.
/// Normal tests never download a gigabyte or require model-capable hardware.
void main() {
  final path = Platform.environment['CV_AI_MODEL'];
  test(
    'real local model proposes valid English and Arabic CV changes',
    () async {
      final engine = await LlamaEngine.load(
        LlamaModel(ModelSource.path(path!)),
        params: const LlamaCppModelParams(
          contextSize: 8192,
          device: ComputeDevice.cpu,
          batchSize: 128,
          microBatchSize: 64,
        ),
      );
      addTearDown(engine.dispose);
      const profile = UserProfile(
        id: 'test',
        details: ProfileDetails(
          fullName: 'Example Candidate',
          summary: 'I build mobile apps using Flutter. I work with a team.',
        ),
        skills: [SkillEntry(id: 'dart', name: 'Dart')],
        projects: [ProjectEntry(id: 'demo', title: 'Demo app')],
      );
      for (final item in [
        (
          const CvAiScope('details'),
          'Rewrite my summary as one professional sentence in English. Only change summary.',
          'details',
        ),
        (
          const CvAiScope('skills'),
          'أضف مهارة Flutter فقط إلى المهارات الحالية.',
          'skills',
        ),
        (
          const CvAiScope('projects'),
          'Remove the project called Demo app.',
          'projects',
        ),
      ]) {
        final prompt = cvAiPrompt(profile, item.$1, item.$2);
        expect((await engine.tokenize(prompt)).length, lessThan(6500));
        final raw = await engine
            .create(
              [
                LlamaChatMessage.fromText(
                  role: LlamaChatRole.user,
                  text: prompt,
                ),
              ],
              params: const GenerationParams(
                maxTokens: 1100,
                temp: .4,
                seed: 42,
              ),
              responseFormat: cvAiResponseFormat(item.$1, request: item.$2),
            )
            .text();
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        stdout.writeln('LOCAL_PROPOSAL ${item.$3}: $raw');
        expect(decoded['reply'], isA<String>(), reason: raw);
        expect(decoded['changes'], isA<List>(), reason: raw);
        final proposal = CvAiProposal.fromJson(decoded);
        final updated = proposal.apply(profile, item.$1);
        expect(proposal.changes, isNotEmpty, reason: raw);
        expect(proposal.changes.every((c) => c.section == item.$3), isTrue);
        if (item.$3 == 'details') {
          expect(
            updated.details.summary,
            isNot(profile.details.summary),
            reason: raw,
          );
        }
        if (item.$3 == 'skills') {
          expect(
            updated.skills.map((s) => s.name),
            containsAll(['Dart', 'Flutter']),
            reason: raw,
          );
          expect(
            updated.skills.first.toJson(),
            profile.skills.first.toJson(),
            reason: raw,
          );
          expect(
            proposal.reply,
            matches(RegExp(r'[\u0600-\u06ff]')),
            reason: raw,
          );
        }
        if (item.$3 == 'projects') expect(updated.projects, isEmpty);
      }
    },
    skip: path == null
        ? 'Set CV_AI_MODEL to a local GGUF to run on-device inference.'
        : false,
    timeout: const Timeout(Duration(minutes: 15)),
  );
}

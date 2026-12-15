import 'dart:convert';
import 'dart:io';

import 'package:cv_portfolio_maker/core/ai/cv_ai_models.dart';
import 'package:cv_portfolio_maker/core/ai/job_match_models.dart';
import 'package:cv_portfolio_maker/core/ai/local_cv_ai.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:llamadart/llamadart.dart';

import 'job_match_test.dart' as fixture;

void main() {
  final path = Platform.environment['CV_AI_MODEL'];
  test(
    'real local model grounds English and Arabic job comparisons and edits',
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
      final context = jobMatchCvContext(fixture.document, fixture.candidate);
      for (final language in ['en', 'ar']) {
        final prompt = jobMatchPrompt(context, fixture.job, language);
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
                maxTokens: 1400,
                temp: .15,
                seed: 42,
              ),
              responseFormat: jobMatchResponseFormatFor(context, fixture.job),
            )
            .text();
        stdout.writeln('LOCAL_JOB_ASSESSMENT $language: $raw');
        final result = JobMatchAssessment.fromJson(
          jsonDecode(raw) as Map<String, dynamic>,
          jobDescription: fixture.job,
          cvContext: context,
          language: language,
        );
        expect(result.requirements, isNotEmpty);
        expect(
          result.requirements.any(
            (item) =>
                item.status == JobRequirementStatus.matched &&
                item.cvEvidence.toLowerCase().contains('flutter'),
          ),
          isTrue,
        );
        final docker = result.requirements
            .where((item) => item.jobEvidence.toLowerCase().contains('docker'))
            .firstOrNull;
        expect(docker, isNotNull);
        expect(docker!.status, JobRequirementStatus.missing);
        if (language == 'ar') {
          expect(result.summary, matches(RegExp(r'[\u0600-\u06ff]')));
        }
      }
      const request =
          'Rewrite only my summary for this mobile developer role using the facts already in my CV.';
      final prompt = cvAiPrompt(
        fixture.candidate,
        const CvAiScope('details'),
        request,
        jobDescription: fixture.job,
      );
      final raw = await engine
          .create(
            [LlamaChatMessage.fromText(role: LlamaChatRole.user, text: prompt)],
            params: const GenerationParams(maxTokens: 1100, temp: .3, seed: 42),
            responseFormat: cvAiResponseFormat(
              const CvAiScope('details'),
              request: request,
              allowAdditions: false,
            ),
          )
          .text();
      stdout.writeln('LOCAL_JOB_EDIT: $raw');
      final proposal = CvAiProposal.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
      final updated = proposal.apply(
        fixture.candidate,
        const CvAiScope('details'),
      );
      expect(updated.details.summary, isNot(fixture.candidate.details.summary));
      expect(
        updated.details.professionalTitle,
        fixture.candidate.details.professionalTitle,
      );
      expect(updated.details.summary!.toLowerCase(), isNot(contains('docker')));
      expect(
        updated.projects.first.toJson(),
        fixture.candidate.projects.first.toJson(),
      );
    },
    skip: path == null ? 'Set CV_AI_MODEL to a local GGUF.' : false,
    timeout: const Timeout(Duration(minutes: 12)),
  );
}

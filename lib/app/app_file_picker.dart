import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'biometric_lock.dart';

/// The system picker temporarily backgrounds Android. Keep the current session
/// and editor alive until both the picker and the activity have returned.
Future<PlatformFile?> pickAppFile(
  WidgetRef ref, {
  required List<String> extensions,
}) => ref
    .read(biometricLockProvider.notifier)
    .runExternalActivity(
      () => FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: extensions,
      ),
    );

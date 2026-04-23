import 'step.dart';

/// Step 8 — upload (STUB in V1). When `upload.enabled` is false,
/// logs a clear disabled-in-config message and points at the AAB from
/// the build step. When enabled, logs the V2-forthcoming message
/// with a link to the Android Publisher API. Either way, succeeds
/// and reports that manual action is required.
class UploadStep implements Step {
  @override
  String get name => 'upload';

  @override
  int get number => 8;

  @override
  Map<String, Object?> inputsFor(StepContext context) => {
        'upload_enabled': context.config.pipeline.upload.enabled,
      };

  @override
  Future<Map<String, dynamic>> run(StepContext context) async {
    final artifactPath =
        context.previousOutputs['build']?['artifact_path'] as String?;

    if (!context.config.pipeline.upload.enabled) {
      context.logger
          .info('  Upload disabled in config. Manual upload required.');
      if (artifactPath != null) {
        context.logger.info('  Artifact: $artifactPath');
      }
      return {'uploaded': false, 'manual_action_required': true};
    }

    context.logger.warn(
      'Automatic upload is not yet implemented in shipnotes V1. '
      'See https://developers.google.com/android-publisher for the '
      'Android Publisher API.',
    );
    if (artifactPath != null) {
      context.logger.info('  Artifact: $artifactPath');
    }
    return {'uploaded': false, 'manual_action_required': true};
  }
}

/// Public library surface for shipnotes.
///
/// Exposes the configuration classes, the pipeline, the logger, and
/// the four extension-seam interfaces. Step implementations, concrete
/// sources, formatters, and providers stay private under `lib/src/`.
library;

export 'src/config.dart'
    show
        AppConfig,
        CommitSourceConfig,
        ConfigException,
        LlmConfig,
        OutputConfig,
        PipelineConfig,
        ShipnotesConfig,
        UploadConfig,
        VersionSourceConfig;
export 'src/formatters/output_formatter.dart' show OutputFormatter;
export 'src/llm/llm_provider.dart' show LLMProvider;
export 'src/logger.dart' show LogLevel, Logger;
export 'src/pipeline.dart' show Pipeline, PipelineResult;
export 'src/sources/commit_source.dart' show Commit, CommitSource;
export 'src/sources/version_source.dart' show VersionBump, VersionSource;

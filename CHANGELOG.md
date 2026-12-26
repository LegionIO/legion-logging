# Legion::Logging Changelog

## [1.5.23] - 2026-12-26

### Added
- Forward `exception_class` and `operation` on ordinary exception hook events for both synchronous and asynchronous logging.

## [1.5.22] - 2026-12-20

### Added
- Batched worker-side output: the async writer now drains up to 64 queued entries per `with_output_batch` call, and `OutputLogger` accumulates their formatted output into a bounded (64 KiB) buffer flushed in a single device write. Oversized messages bypass the buffer and write directly.

## [1.5.21] - 2026-10-30

### Changed
- Enforce a hard retained-byte cap for managed log files: split oversized writes before the per-file limit, trim existing oversized files to their newest bytes, and immediately prune excess archives.
- Capture eligible inherited stdout/stderr through bounded kernel pipes, including raw descriptor and child-process writes; full pipes backpressure producers instead of allocating an unbounded byte queue.
- Coordinate same-path file writers with persistent zero-byte lock sidecars and close regular data descriptors between operations so idle devices cannot pin deleted archives.
- Fail closed on rotation or drain errors rather than append beyond the cap. The bound covers managed file contents, not filesystem metadata, snapshots, external writers, hardlink aliases, or externally retained descriptors.

### Fixed
- Include downstream raw-stdio drains in `stop_async_writer` deadlines, including synchronous and file-only module logging.
- Preserve capture after pre-drain timeouts; wait for worker cleanup before reporting successful disable, and prevent inherited children from controlling parent workers or silently changing their retention policy.
- Preserve existing instance loggers across process-capture disable/re-enable and close destinations if fail-closed descriptor reattachment itself fails.

## [1.5.20] - 2026-10-29

### Added
- Size-based log rotation, on by default (100 MiB x 5 archives), configurable via `logging.rotation`
  (`enabled`, `max_size_mb`, `max_files`, `stdio`) or `setup(rotation: {...})`; `rotation: false` disables it
- `Legion::Logging::RotatingFile`: self-rotating append-mode device used for `log_file:`; reopens if another
  process rotated the path
- `Legion::Logging::StdioRotator`: rotates the file behind stdout/stderr when a supervisor (launchd
  `StandardOutPath`, systemd `append:`) redirected them to an append-mode regular file, using `IO#reopen` so
  raw stderr output follows the new file. Checks are logger-write-driven, not a hard disk quota.

### Fixed
- Preserve current async OutputLogger routing, lifecycle locks, shutdown deadlines, and forwarding settings while integrating rotation (PR #21).
- Honor instance logger rotation overrides and opt-out; rotate distinct stderr files independently, including when stdout is a pipe.
- Preserve nested Settings lookup guards, normalize invalid limits, and reopen remembered paths after external rotation.
- Keep non-regular devices untouched and report rotation failures without discarding the incoming message.

## [1.5.19] - 2026-10-29

### Changed
- Document the complete async contract: bounded backpressure, producer snapshots, worker-side preparation, lifecycle deadlines, reentrant logging, and explicit synchronous boundaries (#22).
- Correct writer callback signatures and describe delivery acknowledgement limits, retained Shipper retries, and raw Logger compatibility (#22).

## [1.5.18] - 2026-10-29

### Fixed
- Preserve producer-side raw Logger admission and message/progname normalization: accepted `with_level` records are not filtered again, and a block's nil result reaches the formatter unchanged (#22).
- Pass captured producer time to raw Logger formatters instead of the later worker dispatch time (#22).

## [1.5.17] - 2026-10-29

### Fixed
- Make async regression cleanup nil-safe so setup failures are not replaced by secondary errors while releasing worker gates (#22; PR #23 review feedback).

## [1.5.16] - 2026-10-29

### Fixed
- Preserve producer timestamps in text/JSON output and producer thread IDs in JSON, including queued standard Logger calls (#22).
- Snapshot mutable raw Logger messages and context before enqueueing so later caller mutation cannot change accepted output.

## [1.5.15] - 2026-10-29

### Changed
- Move normal log and both exception APIs' formatting, redaction, event enrichment, fingerprinting, and envelope preparation onto the async worker (#22).
- Capture producer call sites, timestamps, thread/session context, and shallow input snapshots before enqueueing; preserve component-level overrides during worker output.
- Honor configurable forwarding levels at `logging.transport.log_levels`, retaining warn/error/fatal by default and avoiding duplicate synchronous event construction.

### Fixed
- Avoid implicitly loading Settings from logging and shipping; early redaction defaults no longer hide custom patterns loaded later.

## [1.5.14] - 2026-10-29

### Fixed
- Serialize logger-owned lifecycle transitions so concurrent startup cannot orphan a writer and discard its accepted backlog (#22).
- Reject contending lifecycle calls without blocking callbacks behind their own shutdown join.
- Retry retained shipping batches on a subsequent shutdown call after a previous delivery failure.

## [1.5.13] - 2026-10-29

### Fixed
- Keep startup and shutdown draining on the writer, including accepted work without a running consumer; apply shutdown deadlines without synchronous fallback (#22).
- Retain timed-out workers and queues, reject writes after shutdown, and avoid joining the writer from its own callback.
- Stop the existing writer before reconfiguring outputs; a failed shutdown leaves the configuration intact instead of opening a synchronous bypass.

## [1.5.12] - 2026-10-29

### Fixed
- Route opt-in MethodTracer output through configured async logging instead of direct producer-thread stdout writes (#22).
- Keep failed shipping diagnostics out of the forwarding pipeline to avoid logging-to-shipper feedback loops, and add explicit HTTP write timeouts.
- Clarify that direct transport/export APIs, MultiIO, and hook dispatch are synchronous primitives; their async callers own scheduling.

## [1.5.11] - 2026-10-29

### Fixed
- Move threshold-triggered and explicit Shipper delivery onto one background worker; `flush(timeout:)` waits for delivery without performing sink IO on its caller (#22).
- Bound accepted and in-flight shipping events with `logging.shipper.buffer_size` (default 10,000), preserve failed batches for retry, and wake the worker for flush/shutdown instead of sleeping through requests.

## [1.5.10] - 2026-10-29

### Fixed
- Prevent writer callbacks and hooks from waiting on their own full queue: nested messages are written locally on the writer without recursively forwarding them (#22).
- Preserve nested exception events as local JSON lines and bypass recursive formatting when necessary, without growing an overflow queue or dropping nested messages.

## [1.5.9] - 2026-10-29

### Fixed
- Keep the standard Ruby Logger interface returned by `log`, including `add`, `log`, and raw append, on the configured async writer; preserve producer context for Sinatra/APM consumers (#22).
- Route instance tracing through async logging and raise `ClosedQueueError` for rejected async writes instead of silently performing producer-thread IO.

## [1.5.8] - 2026-10-29

### Fixed
- Queue structured exception publication for both `log_exception` and Helper `handle_exception`, keeping exception-writer callbacks off producer threads when async logging is enabled (#22).
- Preserve captured exception metadata and callback envelopes while retaining synchronous publication for explicit synchronous logging.

## [1.5.7] - 2026-10-29

### Changed
- Document bounded, lossless-in-process queue backpressure as the intentional async saturation policy: producers wait rather than silently dropping logs or growing the queue without a bound (#22).
- Correct async fatal routing and the buffer-size configuration example.

## [1.5.6] - 2026-06-01

### Added
- `task_id:`, `conv_id:`, `request_id:` optional kwargs on all log level methods (`.debug`, `.info`, `.warn`, `.error`, `.fatal`, `.unknown`) in both `Methods` and `TaggedLogger`
- Text formatter appends context ID (`conv_id` or `task_id` fallback) as `{conv_12345}` after the method segment in the prefix
- Text formatter inserts `request_id=<value>` between severity and message when present
- JSON formatter includes `conversation_id` and `request_id` fields when present
- `AsyncWriter::LogEntry` carries `conv_id` and `request_id` for correct propagation to the writer thread
- Thread-local `legion_log_conv_id` and `legion_log_request_id` for block-scoped context without per-call kwargs

## [1.5.5] - 2026-05-27

### Fixed
- `emit_tagged` (used by all Legion::Logging::Helper consumers) now routes through the async writer instead of doing synchronous IO#write — eliminates IO mutex contention across all consumer threads
- `fatal` level now routes through async writer consistently with all other levels
- `log_exception` now writes through async writer instead of direct `log.public_send`
- `Legion::Logging::Logger` defaults to `async: true`, ensuring all per-extension logger instances use non-blocking writes

## [1.5.4] - 2026-05-22

### Added
- Structured log and exception AMQP writer headers now include `legion_protocol_version`, best-effort `x-legion-version`, and transport-standard `x-legion-identity-*` headers when process identity is resolved.
- `log_writer` now receives the same `headers:` and `properties:` envelope metadata shape as `exception_writer`.

## [1.5.3] - 2026-05-13

### Added
- `backtrace_limit:` kwarg on `log_exception` and `handle_exception` (nil=full, 0=suppress, N=cap at N frames)
- `backtrace_limit` key in `Legion::Logging::Settings.default` (defaults to nil — full backtraces)
- Settings-driven default reads from `Legion::Settings[:logging][:backtrace_limit]` when no explicit kwarg is passed

## [1.5.2] - 2026-04-27

### Changed
- Exception stdout/file log lines now include the full backtrace instead of truncating after 10 frames with a `... N more` suffix.

## [1.5.1] - 2026-04-08

### Added
- `Legion::Logging::MethodTracer` module: opt-in TracePoint-based method call tracing with indent-aware call/return output and parameter formatting
- `Helper.included` / `Helper.extended` hooks auto-attach `MethodTracer` when `MethodTracer::ENABLED` is true
- `log_exception` now formats backtrace (up to 10 frames + overflow count) inline in the stdout/file log line
- `Legion::Logging.current_settings` and `.configuration_generation` so helper mixins can refresh memoized tagged loggers after runtime reconfiguration
- Component logger overrides from local `settings`, top-level `Legion::Settings[component]`, and `Legion::Settings.dig(:extensions, component)` for `log_level`, `trace`, `trace_size`, and `extended`
- `Methods#emit_tagged` / `TaggedLogger#dispatch` path so component-level loggers can emit with their own level while preserving tagged context
- Fallback exception event construction in `Helper#handle_exception` when structured exception support is unavailable

### Changed
- `setup` and `Builder#log_level` now default to `debug`
- Default helper/tagged logger behavior enables trace and extended metadata
- `Helper#log` rebuilds memoized `TaggedLogger` instances when logging configuration changes
- Runtime logger settings take precedence over loaded global settings for helper-mixed components

### Fixed
- `setup(async: true)` now tolerates boolean `logging.async` settings without probing for `buffer_size`
- Exception stdout/file output now falls back safely when singleton logger helpers are unavailable
- Structured exception publishing is skipped when the exception writer/EventBuilder path is unavailable
- `TaggedLogger#unknown` falls back to `debug` output when `Legion::Logging.unknown` is unavailable

## [1.4.3] - 2026-04-01

### Added
- `TaggedLogger` lightweight proxy: delegates to singleton for shared stdout/file/async output
- `Helper#derive_log_segments` with class-level `SEGMENT_CACHE` — auto-derives `[llm][router]` from namespace
- `Helper#with_log_context` for block-scoped method name thread-locals (`{dispatch}` in log output)
- `Helper#handle_exception` with direct EventBuilder calls, per-line Rainbow coloring, structured AMQP publish
- `Helper.current_log_method`, `.current_log_segments`, `.current_context` thread-local readers
- `Legion::Logging::Settings` module with logger defaults
- `COMPONENT_MAP` with 18 component types (runners, actors, hooks, absorbers, tools, adapters, middleware, etc.)
- `EXCEPTION_COLORS` map for per-level exception coloring (bold first line, faint backtrace)
- `Thread.current[:legion_context]` support for wire protocol fields (task_id, conversation_id, chain_id)
- Redaction applied to exception stdout output when redaction is enabled
- Method context (`legion_log_method`) included in structured exception events
- `AsyncWriter::LogEntry` carries `segments` and `method_ctx` for thread-local propagation to writer thread
- `Builder#resolve_lex_tag` and `#build_runner_trace` extracted from `text_format`

### Changed
- `Helper#log` returns `TaggedLogger` instead of `Logger.new` (shared output, one async thread)
- `Helper#log_name`/`gem_name`/`gem_spec` replace `log_lex_name`/`lex_gem_name`/`gem_spec_for_lex` with multi-prefix resolution
- `gem_name` and `gem_spec` memoized per instance
- `COMPONENT_REGEX` in Methods expanded from 5 to 18 component types
- `build_writer_context` reads `Thread.current[:legion_log_segments]` instead of stale `@lex_segments` ivar
- `Builder#output` delegates to `set_log` (was parallel implementation)
- `Builder#caller_locations` allocates single frame instead of full stack
- Unknown log level strings default to INFO instead of DEBUG
- `EventBuilder#legion_versions` and `#resolve_gem_spec` memoized
- `EXCEPTION_PRIORITY` extracted to frozen constant in Methods (was inline hash allocation per call)
- `text_format` and `json_format` in Builder read thread-locals for segments and method context

### Fixed
- `fire_log_writer` rescue no longer references undefined `routing_key` variable
- Splunk auth header in `http_transport` — `apply_auth` receives actual URI instead of always evaluating against `URI('/')`
- `TaggedLogger#initialize` accepts `**_opts` splat for unexpected settings keys
- `TaggedLogger#trace` guards nil `size` to prevent `TypeError` on `caller_locations`

### Removed
- `TaggedLogger#runner_exception` (runner business logic, not logging concern)
- `TaggedLogger#log_exception` (use `Helper#handle_exception` instead)
- `Builder#log_level` no-op `@log = log` self-assignment

## [1.4.2] - 2026-03-28

### Added
- `Legion::Logging::CategoryRegistry` module: extension-defined event category registration with `register_category`, `registered_categories`, `category_registered?`, and `category_info` methods
- `Legion::Logging.register_category` and `Legion::Logging.registered_categories` delegate methods on the top-level module
- `category:` keyword argument on `EventBuilder.build` — emits `category` field in structured log events when provided
- `SIEMExporter.format_for_elk` now includes `category` field when the event hash carries `:category` or `"category"`

## [1.4.1] - 2026-03-27

### Fixed
- `require 'time'` added to `event_builder.rb` so `Time#iso8601` is always available in minimal Ruby environments
- `log_writer` / `exception_writer` accessors no longer memoize the no-op default via `||=`; `@log_writer` stays `nil` until a real writer is assigned, which allows `build_writer_context` to correctly short-circuit event building when no writer is configured
- README writer lambda examples updated to show correct keyword argument signatures matching actual call sites

## [1.4.0] - 2026-03-27

### Added
- `log_exception` method in `Methods` — single call for complete structured exception events
- `EventBuilder.build_exception` — builds rich exception payloads with fingerprint, versions, flat caller keys
- `EventBuilder.fingerprint` — MD5 fingerprint of stable error fields for dedup
- `log_writer` / `exception_writer` pluggable lambda slots on `Legion::Logging`
- Size enforcement: 4KB message cap, 8KB payload_summary cap, 64KB total cap
- Vault token, JWT, lease ID, and URI patterns added to Redactor

### Removed
- `Legion::Logging::Hooks` module (`on_fatal`, `on_error`, `on_warn`, `enable_hooks!`, `disable_hooks!`, `clear_hooks!`)
- Hooks replaced by `log_writer` and `exception_writer` lambdas

### Changed
- `AsyncWriter::LogEntry` uses `writer_context` field instead of `hook_context`
- `runner_exception` now delegates to `log_exception` internally

## [1.3.5] - 2026-03-24

### Added
- Automatic PII/PHI redaction in log write path: all log methods (`debug`, `info`, `warn`, `error`, `fatal`, `unknown`) pass string messages through `Legion::Logging::Redactor.redact_string` when `logging.redaction.enabled` is `true` (default: `false`)
- `maybe_redact(message)` private helper on `Legion::Logging::Methods` — no-ops when redaction is disabled, `Redactor` is not defined, or message is not a string
- Hook callbacks (`on_warn`, `on_error`, `on_fatal`) receive already-redacted message so no PHI leaks through hook dispatch

### Fixed
- `redaction_enabled?` guards against recursive `Legion::Settings::Loader` initialization by checking `@loader` ivar directly before calling `dig`; prevents infinite recursion when settings bootstrap calls `Legion::Logging.warn`

## [1.3.4] - 2026-03-24

### Fixed
- `EventBuilder#derive_lex_source` no longer blindly prepends `lex-` to all source names (was causing `add_gem_info` to fail for core gems like `legion-data` with `Could not find 'lex-data'`)
- `EventBuilder#add_gem_info` now tries raw name, `lex-<name>`, and `legion-<name>` prefixes when resolving gem specs (extracted to `resolve_gem_spec` method)

## [1.3.3] - 2026-03-24

### Changed
- Reindex docs: update CLAUDE.md and README with AsyncWriter and Helper module docs

## [1.3.2] - 2026-03-22

### Added
- `Legion::Logging::Helper` module: injectable `log` mixin for LEX extensions
- Derives logger tags from `segments`, `lex_filename`, or class name (in priority order)
- Passes through `settings[:logger]` config when available
- Allows LEX gems to use `legion-logging` directly instead of requiring the full LegionIO framework

## [1.3.1] - 2026-03-22

### Fixed
- Replace `Legion::Settings[:logging, :shipper, ...]` multi-arg bracket calls with `Legion::Settings.dig(...)` — `Settings#[]` only accepts 1 argument, causing `ArgumentError: wrong number of arguments (given 3, expected 1)` on boot
- Affected: `logging.rb` (async buffer_size), `shipper.rb` (5 calls), `redactor.rb`, `file_transport.rb`, `http_transport.rb` (2 calls)

## [1.3.0] - 2026-03-22

### Added
- `Legion::Logging::AsyncWriter`: non-blocking log writer using `SizedQueue` and a dedicated background thread
- Async mode enabled by default on `setup(async: true)` — log calls return immediately
- Configurable buffer size via `Legion::Settings[:logging, :async, :buffer_size]` (default: 10,000)
- Back-pressure: callers block when buffer is full (preserves log completeness)
- `fatal` calls always bypass the async queue (synchronous write)
- `async?`, `start_async_writer`, `stop_async_writer` methods on both singleton and Logger instances
- Hook callbacks (`on_error`, `on_warn`) fire on the writer thread; event context captured on caller thread

### Changed
- `setup` method now accepts `async:` keyword (default: `true`)
- `Logger.new` now accepts `async:` keyword (default: `false` for backward compatibility)

## [1.2.8] - 2026-03-22

### Changed
- Added `warn` output to all silent rescue blocks in builder.rb, event_builder.rb, hooks.rb, redactor.rb, and siem_exporter.rb

## v1.2.7

### Added
- `Legion::Logging::Hooks`: callback registry for fatal/error/warn log events
- `Legion::Logging::EventBuilder`: structured event payload builder with caller, exception, lex, and gem metadata
- `on_fatal`, `on_error`, `on_warn` registration methods on `Legion::Logging`
- `enable_hooks!`, `disable_hooks!`, `clear_hooks!` control methods
- Hook dispatch wired into `fatal`, `error`, `warn` methods in `Methods` module

## v1.2.6

### Added
- `Legion::Logging::Redactor`: PII/PHI redaction module with built-in patterns for SSN, email, phone, MRN, DOB, and credit card numbers
- Sensitive field-name redaction: fields named `password`, `secret`, `token`, `api_key`, `authorization` are always fully redacted
- Recursive redaction of nested hashes and arrays
- Custom pattern support via `Legion::Settings[:logging, :redactor, :custom_patterns]`
- `Legion::Logging::Shipper`: structured log event forwarding to external collectors with batch buffering and level filtering
- `Legion::Logging::Shipper::FileTransport`: writes JSON-lines to rotated log files for pickup by Filebeat/Fluentd
- `Legion::Logging::Shipper::HttpTransport`: POSTs JSON batches to HTTP endpoints (Splunk HEC, ELK Logstash)
- All SIEM shipping features disabled by default; opt-in via `logging.shipper.enabled: true`

## v1.2.5

### Fixed
- Added `logger` gem as runtime dependency for Ruby 4.0 compatibility (removed from default gems)

## v1.2.4

### Fixed
- Expand `~` in log_file paths with `File.expand_path` (fixes `Errno::ENOENT` for paths like `~/.legionio/logs/legion.log`)
- Auto-create parent directories for log files with `FileUtils.mkdir_p`

## v1.2.3

### Changed
- `Builder#text_format` now accepts `lex_segments:` array and formats it as stacked brackets (e.g. `[agentic][cognitive][anchor]`)
- Falls back to legacy `lex:` string kwarg for backward compatibility with existing callers
- `lex: nil` no longer produces a spurious `[]` bracket in log output

## v1.2.2

### Added
- `Legion::Logging::SIEMExporter`: Splunk HEC and ELK log shipping with PHI/PII redaction
- `redact_phi` strips SSN, phone, MRN, and DOB patterns from log text
- `format_for_elk` produces ELK-compatible event hashes

## v1.2.0
Moving from BitBucket to GitHub. All git history is reset from this point on

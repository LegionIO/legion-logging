# frozen_string_literal: true

require 'logger'

module Legion
  module Logging
    # Keeps the standard Logger interface used by Sinatra/APM on the async queue.
    class OutputLogger < ::Logger
      MAX_BATCH_BYTES = 64 * 1024

      attr_accessor :async_writer

      def add(severity, message = nil, progname = nil)
        writer = @async_writer
        return super unless writer && (!writer.current_thread? || @output_batch)

        severity ||= UNKNOWN
        return true if @logdev.nil? || severity < level

        progname ||= @progname
        if message.nil?
          if block_given?
            message = yield
          else
            message = progname
            progname = @progname
          end
        end
        if writer.current_thread?
          return append_output(message: format_message(format_severity(severity), Time.now, progname, message))
        end
        return append_output(message: format_message(format_severity(severity), Time.now, progname, message)) if writer.current_thread?

        enqueue_output(severity: severity, message: message, progname: progname)
      end
      alias log add

      def <<(message)
        writer = @async_writer
        return append_output(message: message) if @output_batch && writer&.current_thread?

        return super unless writer && !writer.current_thread?

        enqueue_output(severity: nil, message: message, progname: nil)
      end

      def with_output_batch
        return yield if @output_batch || !@async_writer&.current_thread?

        @output_batch = String.new(encoding: Encoding::BINARY)
        begin
          yield
        ensure
          begin
            flush_output_batch
          ensure
            @output_batch = nil
          end
        end
      end

      private

      # rubocop:disable Naming/PredicateMethod
      def append_output(message:)
        message = message.to_s.b
        flush_output_batch if @output_batch.bytesize + message.bytesize > MAX_BATCH_BYTES
        if message.bytesize > MAX_BATCH_BYTES
          @logdev.write(message)
        else
          @output_batch << message
        end
        true
      end
      # rubocop:enable Naming/PredicateMethod

      def flush_output_batch
        return if @output_batch.empty?

        @logdev.write(@output_batch.dup)
        @output_batch.clear
      end

      def enqueue_output(severity:, message:, progname:) # rubocop:disable Naming/PredicateMethod
        entry = Legion::Logging::AsyncWriter::OutputEntry.new(
          severity:     severity,
          message:      Legion::Logging::AsyncWriter.snapshot_value(value: message),
          progname:     Legion::Logging::AsyncWriter.snapshot_value(value: progname),
          segments:     Legion::Logging::AsyncWriter.snapshot_value(value: Thread.current[:legion_log_segments]),
          method_ctx:   Legion::Logging::AsyncWriter.snapshot_value(value: Thread.current[:legion_log_method]),
          caller_trace: Legion::Logging::AsyncWriter.snapshot_value(value: Thread.current[:legion_log_caller]),
          conv_id:      Legion::Logging::AsyncWriter.snapshot_value(value: Thread.current[:legion_log_conv_id]),
          request_id:   Legion::Logging::AsyncWriter.snapshot_value(value: Thread.current[:legion_log_request_id]),
          exchange_id:  Legion::Logging::AsyncWriter.snapshot_value(value: Thread.current[:legion_log_exchange_id]),
          chain_id:     Legion::Logging::AsyncWriter.snapshot_value(value: Thread.current[:legion_log_chain_id]),
          origin:       { timestamp: Time.now.utc, thread: Thread.current.object_id }
        )
        raise ClosedQueueError, 'async logging writer is unavailable' unless @async_writer.alive? && @async_writer.push(entry)

        true
      end
    end
  end
end

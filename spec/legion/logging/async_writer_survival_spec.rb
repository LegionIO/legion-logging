# frozen_string_literal: true

require 'legion/logging/async_writer'

# Regression test for LegionIO/legion-logging issue #24:
# A queued CallEntry whose receiver raises a non-StandardError Exception must
# not kill the writer or prevent a later entry from reaching the sink.

class AsyncWriterSurvivalProbeKillError < StandardError
end

RSpec.describe 'AsyncWriter survival (issue #24)' do
  let(:sink) { Queue.new }
  let(:logger) do
    queue = sink
    logger = Object.new
    logger.define_singleton_method(:info) { |message| queue << message }
    logger.define_singleton_method(:warn) { |message| queue << [:warn, message] }
    logger
  end
  let(:writer) { Legion::Logging::AsyncWriter.new(logger) }

  after { writer.stop if writer.alive? }

  def push_killing_call_entry(writer, invoked:)
    receiver = Object.new
    receiver.define_singleton_method(:kill) do
      invoked << :invoked
      raise AsyncWriterSurvivalProbeKillError, 'queued non-StandardError Exception'
    end
    writer.push(Legion::Logging::AsyncWriter::CallEntry.new(
                  receiver: receiver, method_name: :kill, arguments: [], keywords: {}, context: {}
                ))
  end

  def push_follow_up(writer, message:)
    writer.push(Legion::Logging::AsyncWriter::LogEntry.new(
                  level: :info, message: message, writer_context: nil, segments: nil,
                  method_ctx: nil, caller_trace: nil, conv_id: nil, request_id: nil,
                  exchange_id: nil, chain_id: nil, force: false
                ))
  end

  it 'processes a bad deferred call, survives its Exception, and stays alive' do
    writer.start
    invoked = Queue.new
    push_killing_call_entry(writer, invoked: invoked)

    expect(invoked.pop(timeout: 3)).to eq(:invoked)
    expect(writer.alive?).to be(true)
  end

  it 'processes a follow-up entry after a bad deferred call' do
    writer.start
    invoked = Queue.new
    push_killing_call_entry(writer, invoked: invoked)

    expect(invoked.pop(timeout: 3)).to eq(:invoked)
    push_follow_up(writer, message: 'follow-up after bad entry')

    expect(sink.pop(timeout: 3)).to eq('follow-up after bad entry')
    expect(writer.alive?).to be(true)
  end
end

# frozen_string_literal: true

require 'spec_helper'

# Regression test for LegionIO/legion-logging issue #24:
# AsyncWriter#write_entry rescues only StandardError, so a queued CallEntry
# whose receiver raises a non-StandardError Exception (e.g.
# RSpec::Mocks::MockExpectationError) kills the writer thread. Subsequent
# logging then raises ClosedQueueError from Methods#defer_log_call /
# Methods#push_async_entry.

class AsyncWriterSurvivalProbeKillError < ::Exception
end

RSpec.describe 'AsyncWriter survival (issue #24)' do
  subject(:logger) do
    Legion::Logging::Logger.new(level: 'info', log_stdout: false, log_file: File::NULL, async: true)
  end

  let(:writer) { logger.instance_variable_get(:@async_writer) }

  after { logger.stop_async_writer }

  def push_killing_call_entry(writer)
    receiver = Object.new
    receiver.define_singleton_method(:kill) { raise AsyncWriterSurvivalProbeKillError, 'queued non-StandardError Exception' }
    writer.push(Legion::Logging::AsyncWriter::CallEntry.new(
                  receiver: receiver, method_name: :kill, arguments: [], keywords: {}, context: {}
                ))
  end

  it 'keeps the writer thread alive when a queued call raises a non-StandardError Exception' do
    push_killing_call_entry(writer)

    deadline = Time.now + 5
    sleep 0.02 until !writer.alive? || Time.now > deadline
    expect(writer.alive?).to be(true), 'writer thread died after a queued non-StandardError Exception (issue #24)'
  end

  it 'accepts subsequent logging after a queued non-StandardError Exception' do
    push_killing_call_entry(writer)
    deadline = Time.now + 5
    sleep 0.02 until !writer.alive? || Time.now > deadline

    expect { logger.info('follow-up after bad entry') }.not_to raise_error
  end
end

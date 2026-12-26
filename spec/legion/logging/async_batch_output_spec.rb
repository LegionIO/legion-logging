# frozen_string_literal: true

require 'spec_helper'
require 'tmpdir'
require 'stringio'
require 'io/wait'

RSpec.describe 'Bounded asynchronous log output' do
  def batch_entry(message:, request_id: nil)
    Legion::Logging::AsyncWriter::LogEntry.new(
      level: :info, message: message, request_id: request_id, force: false,
      writer_context: nil, segments: nil, method_ctx: nil, caller_trace: nil,
      conv_id: nil, exchange_id: nil, chain_id: nil
    )
  end

  def batch_logger(device:)
    logger = Legion::Logging::OutputLogger.new(device)
    writer = Legion::Logging::AsyncWriter.new(logger)
    logger.async_writer = writer
    logger.formatter = ->(_severity, _time, _progname, message) { "#{Thread.current[:legion_log_request_id]}|#{message}\n" }
    [logger, writer]
  end

  it 'drains queued entries in order without mixing their request identities' do
    output = StringIO.new
    logger, writer = batch_logger(device: output)
    expected = Array.new(150) { |index| "request-#{index}|event-#{index} λ\n" }.join
    150.times do |index|
      writer.push(batch_entry(message: "event-#{index} λ", request_id: "request-#{index}"))
    end

    writer.start
    expect(writer.stop(timeout: 3)).to be(true)
    expect(output.string).to eq(expected)
  ensure
    writer&.stop(timeout: 3)
    logger&.close
  end

  it 'writes an incomplete batch without waiting for another entry or shutdown' do
    reader, destination = IO.pipe
    logger, writer = batch_logger(device: destination)
    writer.start
    writer.push(batch_entry(message: 'visible now', request_id: 'request-live'))

    expect(reader.wait_readable(3)).not_to be_nil
    expect(reader.read_nonblock(1024)).to eq("request-live|visible now\n")
  ensure
    writer&.stop(timeout: 3)
    logger&.close
    reader&.close
  end

  it 'preserves the retained byte stream and hard file bounds across oversized records' do
    Dir.mktmpdir('legion-batch-output') do |directory|
      path = File.join(directory, 'output.log')
      device = Legion::Logging::RotatingFile.new(path: path, max_bytes: 1024, max_files: 3)
      logger, writer = batch_logger(device: device)
      messages = ['before', 'λ' * 40_000, 'after']
      messages.each { |message| writer.push(batch_entry(message: message, request_id: 'request-large')) }
      expected = messages.map { |message| "request-large|#{message}\n" }.join.b

      writer.start
      expect(writer.stop(timeout: 3)).to be(true)
      paths = ["#{path}.3", "#{path}.2", "#{path}.1", path]
      retained = paths.map { |file| File.binread(file) }.join
      expect(paths.map { |file| File.size(file) }).to all(be <= 1024)
      expect(retained).to eq(expected.byteslice(-retained.bytesize, retained.bytesize))
      expect(retained).to end_with("request-large|after\n")
    ensure
      writer&.stop(timeout: 3)
      logger&.close
    end
  end
end
